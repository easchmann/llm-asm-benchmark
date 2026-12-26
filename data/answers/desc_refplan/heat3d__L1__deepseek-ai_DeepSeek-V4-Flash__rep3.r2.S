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
    vzeroupper

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Convert tsteps to half-steps: 2*rdi
    leaq    (%rdi,%rdi), %rdi      # rdi = 2 * tsteps

    # r15 = 8*n*n (bytes per i-plane)
    movq    %rsi, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax
    movq    %rax, %r15

    # r11 = 1 + ((n - 2) & -4)   # vector end (start k=1)
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    leaq    1(%r11), %r11

    # broadcast 0.125 into ymm15
    movq    $0x3FC0000000000000, %rax   # double 0.125
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

.Lhalfstep_loop:
    # rdx = source, rcx = dest
    # for i from 1 to n-2 (so i < n-1)
    movq    $1, %r8
.Li_loop:
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r8
    jge     .Lnext_halfstep_end
    # for j from 1 to n-2 (so j < n-1)
    movq    $1, %r9
.Lj_loop:
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r9
    jge     .Lnext_j

    # Compute offset = ((i*n) + j) * n * 8
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    shlq    $3, %rax

    # Save offset in r13
    movq    %rax, %r13

    # rax = source line pointer (i,j,0) = rdx + offset
    addq    %rdx, %rax
    # r14 = dest line pointer = rcx + offset
    movq    %r13, %r14
    addq    %rcx, %r14

    # rbx = rax - r15 (i-1)
    movq    %rax, %rbx
    subq    %r15, %rbx
    # rbp = rax + r15 (i+1)
    movq    %rax, %rbp
    addq    %r15, %rbp

    # r12 = j-1 line, r13 = j+1 line (both as pointers relative to source)
    movq    %rsi, %r12
    shlq    $3, %r12            # r12 = 8*n
    movq    %rax, %r13
    subq    %r12, %r13          # r13 = j-1 pointer
    movq    %rax, %r12
    addq    %r12, %r12          # r12 = 2*rax (wrong, fix below)
    
    # Actually compute j+1 pointer properly
    movq    %rsi, %r12
    shlq    $3, %r12            # r12 = 8n
    movq    %rax, %r10
    addq    %r12, %r10          # r10 = j+1 pointer
    movq    %r10, %r12          # r12 = j+1

    # Vector part over k
    movq    $1, %r10            # k
    cmpq    %r11, %r10
    jge     .Lscalar_start

.Lvector_loop:
    leaq    (%rax,%r10,8), %rcx   # c = source + 8*k
    vmovupd (%rcx), %ymm0         # c[0..3]

    # d_i = (i+1) - 2*c + (i-1)
    vmovupd (%rbp,%r10,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2

    # d_j = (j+1) - 2*c + (j-1)
    vmovupd (%r12,%r10,8), %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vsubpd  %ymm0, %ymm3, %ymm3
    vaddpd  (%r13,%r10,8), %ymm3, %ymm3

    # d_k = c[k+1] - 2*c + c[k-1]
    vmovupd 8(%rcx), %ymm4
    vsubpd  %ymm0, %ymm4, %ymm4
    vsubpd  %ymm0, %ymm4, %ymm4
    vmovupd -8(%rcx), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # result = c + 0.125*(d_i + d_j + d_k)
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    leaq    (%r14,%r10,8), %rcx
    vmovupd %ymm0, (%rcx)

    addq    $4, %r10
    cmpq    %r11, %r10
    jl      .Lvector_loop

.Lscalar_start:
    # k from r10 to n-1 (k < n-1)
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r10
    jge     .Lend_k
.Lscalar_loop:
    leaq    (%rsi,%r10,8), %rcx   # wrong: need source + 8*k
    # Actually compute source + 8*k
    movq    %r10, %rcx
    shlq    $3, %rcx
    addq    %rax, %rcx
    movsd   (%rcx), %xmm0
    # d_i
    leaq    (%rbp,%r10,8), %rcx
    movsd   (%rcx), %xmm1
    subsd   %xmm0, %xmm1
    subsd   %xmm0, %xmm1
    leaq    (%rbx,%r10,8), %rcx
    addsd   (%rcx), %xmm1
    # d_j
    leaq    (%r12,%r10,8), %rcx
    movsd   (%rcx), %xmm2
    subsd   %xmm0, %xmm2
    subsd   %xmm0, %xmm2
    leaq    (%r13,%r10,8), %rcx
    addsd   (%rcx), %xmm2
    # d_k
    leaq    (%rax,%r10,8), %rcx
    movsd   8(%rcx), %xmm3
    subsd   %xmm0, %xmm3
    subsd   %xmm0, %xmm3
    addq    $8, %rcx
    movsd   -16(%rcx), %xmm4
    addsd   %xmm4, %xmm3

    mulsd   %xmm15, %xmm1
    mulsd   %xmm15, %xmm2
    mulsd   %xmm15, %xmm3
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0

    leaq    (%r14,%r10,8), %rcx
    movsd   %xmm0, (%rcx)

    incq    %r10
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r10
    jl      .Lscalar_loop

.Lend_k:
    incq    %r9
    jmp     .Lj_loop

.Lnext_j:
    incq    %r8
    jmp     .Li_loop

.Lnext_halfstep_end:
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalfstep_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
