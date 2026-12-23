    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .p2align 3
.Lthree_vec:
    .double 3.0, 3.0, 3.0, 3.0

    .section .text

jacobi1d:
    pushq   %r12
    pushq   %r13

    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r11          # r11 = tsteps (outer counter)
    movq    %rdx, %r12          # r12 = A base
    movq    %rcx, %r13          # r13 = B base
    leaq    -2(%rsi), %r10      # r10 = n-2 (interior count)

.Louter:
    # ---- Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1..n-2 ----
    leaq    8(%r12), %r8        # r8 = &A[1]
    leaq    8(%r13), %r9        # r9 = &B[1]
    movq    %r10, %r15          # r15 = remaining count

    cmpq    $4, %r15
    jl      .Ls1_scalar
    jmp     .Ls1_check
.Ls1_main:
    vmovupd -8(%r8),  %ymm1     # A[i-1 .. i+2]
    vmovupd  (%r8),   %ymm0     # A[i   .. i+3]
    vmovupd  8(%r8),  %ymm2     # A[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vdivpd  .Lthree_vec(%rip), %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    subq    $4,  %r15
.Ls1_check:
    cmpq    $4, %r15
    jge     .Ls1_main
    jmp     .Ls1_done
.Ls1_scalar:
    testq   %r15, %r15
    jle     .Ls1_done
.Ls1_loop:
    movsd   -8(%r8), %xmm1
    movsd    (%r8),  %xmm0
    movsd   8(%r8),  %xmm2
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    divsd   .Lthree_vec(%rip), %xmm1
    movsd   %xmm1, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r15
    jmp     .Ls1_loop
.Ls1_done:

    # ---- Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1..n-2 ----
    leaq    8(%r13), %r8        # r8 = &B[1]
    leaq    8(%r12), %r9        # r9 = &A[1]
    movq    %r10, %r15          # r15 = remaining count

    cmpq    $4, %r15
    jl      .Ls2_scalar
    jmp     .Ls2_check
.Ls2_main:
    vmovupd -8(%r8),  %ymm1
    vmovupd  (%r8),   %ymm0
    vmovupd  8(%r8),  %ymm2
    vaddpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vdivpd  .Lthree_vec(%rip), %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    subq    $4,  %r15
.Ls2_check:
    cmpq    $4, %r15
    jge     .Ls2_main
    jmp     .Ls2_done
.Ls2_scalar:
    testq   %r15, %r15
    jle     .Ls2_done
.Ls2_loop:
    movsd   -8(%r8), %xmm1
    movsd    (%r8),  %xmm0
    movsd   8(%r8),  %xmm2
    addsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1
    divsd   .Lthree_vec(%rip), %xmm1
    movsd   %xmm1, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r15
    jmp     .Ls2_loop
.Ls2_done:

    decq    %r11
    jnz     .Louter

    vzeroupper
    popq    %r13
    popq    %r12
    ret

    .size jacobi1d, .-jacobi1d
