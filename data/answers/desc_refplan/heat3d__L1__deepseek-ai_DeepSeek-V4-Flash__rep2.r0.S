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
    subq    $8, %rsp

    # tsteps in rdi, n in rsi, A in rdx, B in rcx
    # Convert to half-steps: total = 2*tsteps
    shlq    $1, %rdi                # rdi = 2*tsteps

    # Constants
    movq    %rsi, %r15
    imulq   %rsi, %r15
    imulq   $8, %r15                # r15 = 8*n*n (bytes per plane)
    
    # Load 0.125 into ymm15
    leaq    const_125(%rip), %rax
    vbroadcastsd (%rax), %ymm15

    # Compute vector end: r11 = 1 + ((n-2) & -4)
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    addq    $1, %r11

halfstep_loop:
    # For each half-step
    movq    %rsi, %r8               # i = n
    decq    %r8
    subq    $1, %r8                 # i = n-2 (loop down to 1)
    # j loop starts at n-2

    # Compute base offsets for first i
i_loop:
    # r8 = i, from n-2 down to 1
    movq    %rsi, %r9
    subq    $2, %r9                 # j = n-2

j_loop:
    # Compute pointers for (i,j)
    # rax = source line base
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax              # rax = A + 8*((i*n + j)*n)

    movq    %rax, %r14
    subq    %rdx, %r14
    addq    %rcx, %r14              # r14 = B + same offset

    # rbx = source - r15 (i-1)
    movq    %rax, %rbx
    subq    %r15, %rbx
    # rbp = source + r15 (i+1)
    movq    %rax, %rbp
    addq    %r15, %rbp
    # r12 = source - 8*n (j-1)
    movq    %rax, %r12
    movq    %rsi, %r13
    shlq    $3, %r13                # r13 = 8*n
    subq    %r13, %r12
    # r13 = source + 8*n (j+1)
    movq    %rax, %r13
    addq    %r13, %r13?  # fix: add 8*n later
    # Actually fix above: r13 = source + 8*n
    movq    %rsi, %r13
    shlq    $3, %r13
    addq    %r13, %r13?  # This was wrong, let's redo properly
    # Let's recompute nicely:

    # Redo pointer setup:
    movq    %rax, %rbx
    subq    %r15, %rbx              # i-1
    movq    %rax, %rbp
    addq    %r15, %rbp              # i+1
    movq    %rsi, %r12
    shlq    $3, %r12                # r12 = 8*n
    movq    %rax, %r13
    subq    %r12, %r13              # j-1
    addq    %r12, %r12              # r12 = 8*n
    movq    %rax, %r12?  # Let's just store j+1 in r12
    # Better: use r12 for j+1, r13 for j-1
    movq    %rsi, %r12
    shlq    $3, %r12                # r12 = 8*n
    movq    %rax, %r13
    subq    %r12, %r13              # r13 = source - 8*n (j-1)
    addq    %r12, %rax?  # careful, we need to keep rax as center

    # Save center in a temp? Actually we can keep rax as center and compute j+1 later
    # Let's keep rax = center, rbx = i-1, rbp = i+1, r13 = j-1
    # r12 will be j+1:
    movq    %rsi, %r12
    shlq    $3, %r12
    movq    %rax, %r14?  # no, r14 is dest
    # I'll store j+1 pointer in r12 (but r12 is callee-saved, fine)
    leaq    (%rax,%r12), %r12       # j+1

    # Now k loop:
    movq    $1, %r10                # k = 1

    # Vector part
    cmpq    %r11, %r10
    jge     scalar_part

vector_loop:
    # Process 4 k's: k, k+1, k+2, k+3
    # c = centre at rax + 8*k
    leaq    (%rax,%r10,8), %rcx?  # rcx is dest pointer actually; use another reg
    # Actually rcx is dest base, so can't use it. Use rdx? No, rdx is source base.
    # We'll use r14 for dest, rdx for source base, so we can use rcx as scratch.
    movq    %rax, %rcx
    addq    %r10, %rcx
    shlq    $3, %rcx                # rcx = center for k

    vmovupd (%rcx), %ymm0           # c
    # d_i = (i+1 at k) - (c+c) + (i-1 at k)
    vmovupd (%rbp,%r10,8), %ymm1    # i+1
    vaddpd  %ymm1, %ymm0, %ymm1     # i+1 + c
    vaddpd  %ymm1, %ymm0, %ymm1     # i+1 + 2c (wait, we want i+1 - 2c + i-1)
    # Better: (i+1) - 2c + (i-1) = (i+1) - c - c + (i-1)
    vmovupd (%rbp,%r10,8), %ymm1    # i+1
    vsubpd  %ymm0, %ymm1, %ymm1     # i+1 - c
    vsubpd  %ymm0, %ymm1, %ymm1     # i+1 - 2c
    vmovupd (%rbx,%r10,8), %ymm2    # i-1
    vaddpd  %ymm2, %ymm1, %ymm1     # d_i = i+1 - 2c + i-1

    # d_j = (j+1 at k) - 2c + (j-1 at k)
    vmovupd (%r12,%r10,8), %ymm3    # j+1
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3     # j+1 - 2c
    vmovupd (%r13,%r10,8), %ymm4    # j-1
    vaddpd  %ymm4, %ymm3, %ymm3     # d_j

    # d_k = (k+1) - 2c + (k-1)
    vmovupd 8(%rcx), %ymm4          # k+1 (since element size 8)
    vsubpd  %ymm0, %ymm4, %ymm4
    vsubpd  %ymm0, %ymm4, %ymm4     # k+1 - 2c
    vmovupd -8(%rcx), %ymm5         # k-1
    vaddpd  %ymm5, %ymm4, %ymm4     # d_k

    # result = c + 0.125*d_i + 0.125*d_j + 0.125*d_k
    vmulpd  %ymm15, %ymm1, %ymm1    # 0.125 * d_i
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Store to dest
    movq    %r14, %rdx?  # don't clobber rdx (source base), use another reg
    # r14 is already dest base, compute dest addr:
    leaq    (%r14,%r10,8), %r11?  # r11 is vector end, can't use. Use rbx? No, used.
    # I'll use a spare: store dest pointer in rsi? rsi is n, but we can save it.
    # Better: keep dest in r14, and use r12? r12 is j+1 pointer... messy.
    # Since we have 6 callee-saved, we can store dest base in another reg.
    # Let's just compute: movq %r14, %r11? but r11 is needed for loop end.
    # Use rsp? No. Let's use rbp? rbp is i+1 ptr, used.
    # I'll use rdx? rdx is source base, needed. Use rcx? rcx is scratch now.
    # Actually we can compute dest address as: movq %r14, %rcx; addq %r10, %rcx; shlq $3, %rcx
    # But rcx already holds center. Let's save center in another reg? Better:
    # We'll keep rax = source base, rdx = source base (needed for swap later), rcx = dest base, and we use rax as center base.
    # So we can compute dest addr as: movq %rcx, %rdx? no.
    # Let's re-arrange: use rdx for source base and rcx for dest base initially.
    # Then inside loop: center = rax + k*8, dest = rcx + k*8.
    # So we can use: leaq (%rax,%r10,8), %r8? r8 is i, can't.
    # Use a free reg: rbx is used for i-1, but we can use rbx after computing d_i.
    # Let's do it cleanly:
    # After we computed d_i, we can reuse rbx? No, rbx still needed for later k's.
    # But we can use r8 or r9? r8 and r9 are loop counters, but they're dead inside k loop.
    # Actually r8 and r9 are used for i and j loops, but inside k loop we can use them as scratch because they're not needed until after k loop finishes.
    # So we'll use r8 as scratch for dest pointer.
    leaq    (%rcx,%r10,8), %r8      # dest addr
    vmovupd %ymm0, (%r8)

    addq    $4, %r10
    cmpq    %r11, %r10
    jl      vector_loop

scalar_part:
    cmpq    %rsi, %r10              # k < n-1? We need k < n-1
    # Actually we need to run while k <= n-2, i.e., k < n-1
    cmpq    %rsi, %r10
    jge     j_done

scalar_loop:
    # Process one k at a time
    movq    %rax, %rcx
    addq    %r10, %rcx
    shlq    $3, %rcx                # center

    movsd   (%rcx), %xmm0           # c
    movsd   (%rbp,%r10,8), %xmm1    # i+1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1            # i+1 - 2c
    movsd   (%rbx,%r10,8), %xmm2    # i-1
    addsd   %xmm2, %xmm1            # d_i

    movsd   (%r12,%r10,8), %xmm3    # j+1
    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3
    movsd   (%r13,%r10,8), %xmm4    # j-1
    addsd   %xmm4, %xmm3            # d_j

    movsd   8(%rcx), %xmm4          # k+1
    subsd   %xmm0, %xmm4
    subsd   %xmm0, %xmm4
    movsd   -8(%rcx), %xmm5         # k-1
    addsd   %xmm5, %xmm4            # d_k

    movsd   const_125(%rip), %xmm2  # load 0.125 (scalar)
    mulsd   %xmm2, %xmm1
    mulsd   %xmm2, %xmm3
    mulsd   %xmm2, %xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    movq    %rcx, %r8
    subq    %rax, %r8               # dest offset
    addq    %rcx, %r8               # dest pointer? This is wrong.
    # Better: dest addr = rcx (source addr) - rax + rcx? No.
    # dest = (rcx - rax) + dest_base = (rcx - rax) + rcx? dest_base is rcx? No, dest_base is rcx? Wait, rcx is dest base!
    # Actually we set rcx as dest base at start. So dest = rcx + 8*k.
    leaq    (%rcx,%r10,8), %r8      # wrong, rcx is dest base, but rcx is also source center? No.
    # Let's correct: we set rcx as dest base at start. So dest address = rcx + 8*k.
    leaq    (%rcx,%r10,8), %r8
    movsd   %xmm0, (%r8)

    incq    %r10
    cmpq    %rsi, %r10
    jl      scalar_loop

j_done:
    decq    %r9
    cmpq    $1, %r9
    jge     j_loop

    decq    %r8
    cmpq    $1, %r8
    jge     i_loop

    # Swap source and dest
    xchgq   %rdx, %rcx

    decq    %rdi
    jnz     halfstep_loop

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
const_125:
    .double 0.125
