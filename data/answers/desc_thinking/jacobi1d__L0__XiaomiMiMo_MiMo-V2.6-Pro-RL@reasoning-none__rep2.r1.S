.globl jacobi1d
.text
.p2align 4,,15

# constants
.section .rodata
.align 8
.LCdiv3:
    .double 0.333333333333333333333

.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp

    # broadcast /3.0
    vbroadcastsd .LCdiv3(%rip), %ymm0
    vmovapd  %ymm0, %ymm15

    # interior count = n-2
    movq    %rsi, %r8
    subq    $2, %r8           # r8 = n-2

    # lower bound
    lea     1(%rdx), %r9      # not used; use index arithmetic instead

    # We'll use pointers
    # Phase1: B[i] = (A[i-1]+A[i]+A[i+1]) for i=1..n-2
    # Phase2: A[i] = (B[i-1]+B[i]+B[i+1]) for i=1..n-2

.Ltime:
    cmpq    $0, %rdi
    jle     .Ldone
    decq    %rdi              # tsteps--

    # ==== Phase 1: B from A ====
    movq    %rdx, %r10        # r10 = &A[0]
    movq    %rcx, %r11        # r11 = &B[1]
    movq    %r8, %rax         # rax = n-2

    # vector loop: process 4 elements at a time
    movq    %rax, %r12
    shrq    $2, %r12          # num vec iters
    testq   %r12, %r12
    jz      .Lp1_scalar

.Lp1_vec:
    # load A[i-1]..A[i+2] (4 elems starting at A[0])
    vmovupd (%r10), %ymm2        # ymm2 = A[i-1],A[i],A[i+1],A[i+2]
    vmovupd 8(%r10), %ymm3       # ymm3 = A[i],A[i+1],A[i+2],A[i+3]
    vmovupd 16(%r10), %ymm4      # ymm4 = A[i+1],A[i+2],A[i+3],A[i+4]
    vaddpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)        # B[i..i+3]

    addq    $32, %r10            # advance A by 4 elements (i+=4)
    addq    $32, %r11            # advance B by 4 elements
    decq    %r12
    jnz     .Lp1_vec

    # compute remaining elements in scalar
    movq    %rax, %r12
    andq    $3, %r12
    je      .Lp1_done

.Lp1_scalar:
    # r10 points to A[i-1] (current i)
    # r11 points to B[i]
    vmovsd  (%r10), %xmm2
    vmovsd  8(%r10), %xmm3
    vmovsd  16(%r10), %xmm4
    vaddsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm2
    vmulsd  .LCdiv3(%rip), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %r12
    jnz     .Lp1_scalar

.Lp1_done:

    # ==== Phase 2: A from B ====
    movq    %rcx, %r10        # r10 = &B[0]
    movq    %rdx, %r11        # r11 = &A[1]
    movq    %rax, %r12
    shrq    $2, %r12
    testq   %r12, %r12
    jz      .Lp2_scalar

.Lp2_vec:
    vmovupd (%r10), %ymm2
    vmovupd 8(%r10), %ymm3
    vmovupd 16(%r10), %ymm4
    vaddpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)

    addq    $32, %r10
    addq    $32, %r11
    decq    %r12
    jnz     .Lp2_vec

    movq    %rax, %r12
    andq    $3, %r12
    je      .Lp2_done

.Lp2_scalar:
    vmovsd  (%r10), %xmm2
    vmovsd  8(%r10), %xmm3
    vmovsd  16(%r10), %xmm4
    vaddsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm2
    vmulsd  .LCdiv3(%rip), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %r12
    jnz     .Lp2_scalar

.Lp2_done:
    jmp     .Ltime

.Ldone:
    vzeroupper
    popq    %rbp
    ret
