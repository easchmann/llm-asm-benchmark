    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = 2 * tsteps (half-steps)
    addq    %rdi, %rdi

    # Load 0.125 into ymm15
    vbroadcastsd .Lcoef(%rip), %ymm15

    # r15 = 8 * n * n (bytes per i-plane)
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r15

    # r11 = 1 + ((n - 2) & -4)  -- end of vector k loop
    leaq    -2(%rsi), %rcx
    andq    $-4, %rcx
    leaq    1(%rcx), %r11

    # Use rbp for destination base (callee-saved already)
    movq    %rcx, %rbx          # wait, rcx was used, but we already stored r11 correctly
    # Actually we used rcx temporarily; now rbx is free. Store dest base in rbx.
    movq    %rcx, %rbx          # no, that's old rcx from above which is n-2 masked. We need dest pointer.
    # Let's reset: rbx = destination base (A or B depending on what rcx holds at entry)
    # But rcx already holds destination base at entry. So save it now.
    movq    %rcx, %rbx          # rbx = destination base (rcx at entry)
    movq    %rdx, %rcx          # source base is in rdx, but we can just keep using rdx for source and rbx for dest.

    # Actually let's re-do cleanly: entry: rdi=tsteps, rsi=n, rdx=A, rcx=B
    # We'll keep rdx = source base, rbx = dest base.
    movq    %rcx, %rbx

    # r11 = vector end (already computed correctly and stored in r11)

    # For each half-step
.Lhalf_step:
    # i loop: i from 1 to n-2
    movq    $1, %r8
.Li_loop:
    cmpq    %rsi, %r8
    jge     .Lend_i

    # j loop: j from 1 to n-2
    movq    $1, %r9
.Lj_loop:
    cmpq    %rsi, %r9
    jge     .Lend_j

    # Compute source line pointer rax = source + 8*((i*n + j)*n)
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    addq    %rdx, %rax          # rax = source line (i,j,0)

    # Destination line pointer r14 = dest + same offset
    movq    %rax, %r14
    subq    %rdx, %r14
    addq    %rbx, %r14

    # Line pointers for neighbours
    # rbx_old = source line (wait, rbx is dest base now; use r12, r13, rbp, r15 for temps)
    # But we already have r14 for dest line. For neighbours we need:
    # rbp = line i+1, r12 = line j-1, r13 = line j+1, but rbp is also used for dest base? No, we moved dest base to rbx.
    # So now rbp is free. Use rbp = line i+1, r12 = line j-1, r13 = line j+1.
    # rbx is dest base, we won't touch it.

    # line i-1: r12? No, we'll use r12 for j-1. Need another for i-1. Use rbp for i-1? But we need i+1 too.
    # Let's assign: rbp = line i-1, r12 = line i+1, r13 = line j-1, r14 = dest line (already).
    # Wait r14 is dest line, but we also need j+1. Use r15? But r15 holds plane size. We need more registers.
    # We have 6 callee-saved: rbx, rbp, r12, r13, r14, r15.
    # Use: rbx = dest base (already)
    #      rbp = source line (i-1)
    #      r12 = source line (i+1)
    #      r13 = source line (j-1)
    #      r14 = dest line (current)
    #      r15 = plane size (already)
    # Then we need j+1: we can recompute quickly from rax and n.
    # Also we need k-1 and k+1 internally, which we do via addressing.

    # So:
    # rbp = rax - r15  (i-1)
    movq    %rax, %rbp
    subq    %r15, %rbp
    # r12 = rax + r15  (i+1)
    movq    %rax, %r12
    addq    %r15, %r12
    # r13 = rax - 8*n (j-1)
    leaq    -8(%rax), %r13     # wrong: need -8*n
    movq    %rsi, %rcx
    shlq    $3, %rcx
    subq    %rcx, %r13
    # j+1 = rax + 8*n, we can compute on the fly in the k loop using r14? No, we need it as base.
    # Let's just compute j+1 pointer into a temporary register for the k loop. Use a scratch register like r10? r10 is k index.
    # We can compute j+1 base into a separate register that we keep throughout the k loop. Let's use rbx? No, rbx is dest base.
    # We'll allocate r10 = k index, r11 = vector end, so we can't use those.
    # We need one more register for j+1. We can recompute it each iteration in the k loop, but that would be slow.
    # Better: we have rdx = source base, we can use rax itself? rax points to (i,j) line. But we need j+1 base.
    # Let's compute j+1 base into a register that we can keep; let's use r9? r9 is j index.
    # We have enough: we'll keep j+1 pointer in r8? r8 is i index.
    # Let's restructure: we'll keep the j+1 pointer in a dedicated register. Since we have 6 callee-saved, we can use all of them:
    #   rbx = dest base
    #   r12 = i-1 line
    #   r13 = i+1 line
    #   r14 = dest line (current)
    #   r15 = plane size
    #   rbp = j-1 line
    #   Then j+1: we can recompute from rax each iteration, but that's okay for correctness.
    #   Actually we can compute j+1 as rax + 8*n, and store in a free register – we have r8, r9, r10, r11 all free? r8=i, r9=j, r10=k, r11=vec_end. So we can use r8? No, r8 is i. We'll just recompute each time in the k loop – it's fine.

    # Let's fix: set r12 = i-1, r13 = i+1, rbp = j-1, r14 = dest, and for j+1 we compute as rax + 8*n in a temporary register inside the k loop (we can use rcx, but rcx is free after we moved it).

    # However, the original crash came from overwriting rcx (dest base) and r11 (vec end). Now we use rbx for dest base and r11 is not touched. But inside the loop we need temporary registers. We'll use rcx and rax as temps.

    # So:
    # r12 = rax - r15  (i-1)
    # r13 = rax + r15  (i+1)
    # rbp = rax - 8*n  (j-1)
    movq    %rax, %r12
    subq    %r15, %r12
    movq    %rax, %r13
    addq    %r15, %r13
    movq    %rsi, %rcx
    shlq    $3, %rcx
    movq    %rax, %rbp
    subq    %rcx, %rbp

    # k loop, vector part
    movq    $1, %r10
.Lk_vec:
    cmpq    %r11, %r10
    jge     .Lk_scalar

    # Load centre 4 doubles from source at rax+8*k
    vmovupd (%rax,%r10,8), %ymm0

    # d_i = (line i+1) - 2*c + (line i-1)
    vmovupd (%r13,%r10,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r12,%r10,8), %ymm1, %ymm1

    # d_j = (line j+1) - 2*c + (line j-1)
    # compute j+1 pointer: rax + 8*n, temporarily use rcx
    movq    %rsi, %rcx
    shlq    $3, %rcx
    movq    %rax, %r8
    addq    %rcx, %r8
    vmovupd (%r8,%r10,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%rbp,%r10,8), %ymm2, %ymm2

    # d_k = (k+1) - 2*c + (k-1)
    vmovupd 8(%rax,%r10,8), %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vmovupd -8(%rax,%r10,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    vaddpd  %ymm2, %ymm1, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  %ymm0, %ymm5, %ymm5

    vmovupd %ymm5, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lk_vec

.Lk_scalar:
    cmpq    %rsi, %r10
    jge     .Lend_k

    movsd   (%rax,%r10,8), %xmm0
    # d_i
    movsd   (%r13,%r10,8), %xmm1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1
    addsd   (%r12,%r10,8), %xmm1
    # d_j
    movq    %rsi, %rcx
    shlq    $3, %rcx
    movq    %rax, %r8
    addq    %rcx, %r8
    movsd   (%r8,%r10,8), %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2
    addsd   (%rbp,%r10,8), %xmm2
    # d_k
    movsd   8(%rax,%r10,8), %xmm3
    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3
    addsd   -8(%rax,%r10,8), %xmm3

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm15, %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14,%r10,8)

    incq    %r10
    jmp     .Lk_scalar

.Lend_k:
    incq    %r9
    jmp     .Lj_loop

.Lend_j:
    incq    %r8
    jmp     .Li_loop

.Lend_i:
    # swap source and destination
    movq    %rdx, %rcx
    movq    %rbx, %rdx
    movq    %rcx, %rbx
    decq    %rdi
    jnz     .Lhalf_step

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   heat3d, .-heat3d

    .section .rodata
.Lcoef:
    .double 0.125
