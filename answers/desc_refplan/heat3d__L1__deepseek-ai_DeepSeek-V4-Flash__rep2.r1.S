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

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    shlq    $1, %rdi                # rdi = 2*tsteps

    # r15 = 8*n*n (bytes per i-plane)
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    # Load 0.125 broadcast into ymm15
    leaq    const_125(%rip), %rax
    vbroadcastsd (%rax), %ymm15

    # r11 = 1 + ((n-2) & -4)  (first multiple of 4 >= 1, also >= 1)
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    addq    $1, %r11

halfstep_loop:
    movq    %rsi, %r8
    subq    $2, %r8                 # i = n-2 initial

i_loop:
    movq    %rsi, %r9
    subq    $2, %r9                 # j = n-2 initial

j_loop:
    # Compute source base offset for (i,j): ((i*n + j)*n)*8
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax                # byte offset

    movq    %rdx, %rbx              # source base (we'll keep rdx for swapping)
    addq    %rax, %rbx              # rbx = source line (i,j,0)

    movq    %rcx, %r14              # dest base
    addq    %rax, %r14              # r14 = dest line (i,j,0)

    # r8 = i, r9 = j (need them for loop bounds)
    # r15 = 8*n*n  (plane stride)
    # rbx = center line
    # rbp = i+1 line
    # r12 = i-1 line
    # r13 = j-1 line
    # r10 = j+1 line (will compute)

    movq    %rbx, %rbp
    addq    %r15, %rbp              # i+1

    movq    %rbx, %r12
    subq    %r15, %r12              # i-1

    movq    %rsi, %r10
    shlq    $3, %r10                # r10 = 8*n
    movq    %rbx, %r13
    subq    %r10, %r13              # j-1
    addq    %r10, %rbx              # we'll use rbx for j+1 later; but we need center line too
    # Actually, fix: we need center line saved. We'll use rax as offset and rdx/rcx as bases.
    # better: compute all needed lines into temp registers

    # Recompute cleanly:
    movq    %rdx, %rbx
    addq    %rax, %rbx              # center line source
    movq    %rcx, %r14
    addq    %rax, %r14              # center line dest

    movq    %rbx, %rbp
    addq    %r15, %rbp              # i+1
    movq    %rbx, %r12
    subq    %r15, %r12              # i-1

    movq    %rsi, %r10
    shlq    $3, %r10                # 8*n
    movq    %rbx, %r13
    subq    %r10, %r13              # j-1
    movq    %rbx, %r10
    addq    %r10, %r10?  # no, we already shifted
    # r10 currently = 8*n, so j+1 line = rbx + 8*n
    movq    %rbx, %rax              # use rax as temp for j+1 pointer
    addq    %r10, %rax              # rax = j+1 line

    # Now we have:
    # rbx = center line source
    # r14 = center line dest
    # rbp = i+1
    # r12 = i-1
    # r13 = j-1
    # rax = j+1
    # Keep r10 as scratch later

    # k loop
    movq    $1, %r10                # k = 1
    cmpq    %r11, %r10
    jge     scalar_part_j

vector_loop:
    # Process k, k+1, k+2, k+3
    # center vector = [rbx + 8*k]
    leaq    (%rbx,%r10,8), %rcx     # rcx = &center[k]

    vmovupd (%rcx), %ymm0           # c
    # d_i = (i+1) - 2c + (i-1)
    vmovupd (%rbp,%r10,8), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r12,%r10,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1     # d_i

    # d_j = (j+1) - 2c + (j-1)
    vmovupd (%rax,%r10,8), %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vmovupd (%r13,%r10,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3     # d_j

    # d_k = (k+1) - 2c + (k-1)
    vmovupd 8(%rcx), %ymm4
    vsubpd  %ymm0, %ymm4, %ymm4
    vsubpd  %ymm0, %ymm4, %ymm4
    vmovupd -8(%rcx), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4     # d_k

    # result = c + 0.125*d_i + 0.125*d_j + 0.125*d_k
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # store to dest: r14 + 8*k
    leaq    (%r14,%r10,8), %rdx2?  # can't use rdx, it's source base
    # Use r8 (i is saved in r8, but we can push it? better keep i in r8, j in r9, and use other regs)
    # rdi is loop counter, let's use rdi as scratch? No, need it.
    # We'll use rsi (n) – but we can push n to stack if needed. Actually rsi not needed inside k loop.
    movq    %r14, %r11?  # r11 is loop bound, can't.
    # Use r10? r10 is k, can't.
    # Use rdx? rdx is source base – but we've already loaded all data.
    # Use rcx? rcx is currently center pointer, but after we've used it we can overwrite.
    movq    %r14, %r8              # save dest base temporarily? No, r8 is i.
    # Save dest base to a stack slot
    movq    %r14, (%rsp)           # store dest base
    leaq    (%r14,%r10,8), %r8     # using r8 as scratch because i is not needed until after j loop? Actually it is currently i – we need to preserve i across j loop!
    # I'll use rdx inside the k loop because source base isn't needed until after we finish all k's for this (i,j)
    movq    %rdx, %r8              # save source base? no.
    # Actually rdx is only needed at the very end to swap. So we can use rdx as scratch inside k loop.
    leaq    (%r14,%r10,8), %rdx    # now rdx = dest pointer
    vmovupd %ymm0, (%rdx)

    addq    $4, %r10
    cmpq    %r11, %r10
    jl      vector_loop

scalar_part_j:
    cmpq    %rsi, %r10
    jge     j_done

scalar_loop:
    movq    %rbx, %rcx
    addq    %r10, %rcx
    shlq    $3, %rcx                # center addr

    movsd   (%rcx), %xmm0
    movsd   (%rbp,%r10,8), %xmm1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1
    movsd   (%r12,%r10,8), %xmm2
    addsd   %xmm2, %xmm1            # d_i

    movsd   (%rax,%r10,8), %xmm3
    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3
    movsd   (%r13,%r10,8), %xmm4
    addsd   %xmm4, %xmm3            # d_j

    movsd   8(%rcx), %xmm4
    subsd   %xmm0, %xmm4
    subsd   %xmm0, %xmm4
    movsd   -8(%rcx), %xmm5
    addsd   %xmm5, %xmm4            # d_k

    mulsd   const_125(%rip), %xmm1
    mulsd   const_125(%rip), %xmm3
    mulsd   const_125(%rip), %xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    leaq    (%r14,%r10,8), %rdx
    movsd   %xmm0, (%rdx)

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

    # swap source/dest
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
