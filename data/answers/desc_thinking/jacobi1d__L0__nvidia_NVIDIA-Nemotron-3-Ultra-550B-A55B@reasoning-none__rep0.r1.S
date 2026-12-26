    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
    .align  32
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp        # tsteps
    movq    %rsi, %r10        # n
    movq    %rdx, %r11        # A
    movq    %rcx, %r12        # B

    # precompute (n-2) * 8 = bytes of interior elements
    leaq    -2(%r10), %r13
    imulq   $8, %r13, %r13    # r13 = bytes interior

    # broadcast 1/3
    movsd   .LC0(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

.Louter:
    testq   %rbp, %rbp
    jle     .Lend

    # ---------- pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3  for i=1..n-2 ----------
    leaq    (%r11), %r8       # srcA = A
    leaq    (%r12), %r9       # dstB = B
    xorl    %eax, %eax        # offset = 0

    # ------- handle first interior element i=1 (needs A[0],A[1],A[2]) ----------
    movsd   (%r8), %xmm0      # A[0]
    movsd   8(%r8), %xmm1     # A[1]
    movsd   16(%r8), %xmm2    # A[2]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r9)      # B[1]

    # ------- vector loop for i=2..n-3 step 4 -------
    leaq    16(%r8), %r8      # A+2
    leaq    16(%r9), %r9      # B+2
    subq    $4, %r13
    jle     .Lscalar_tail1

.Lvec1:
    vmovupd (%r8), %ymm0      # A[i-1 .. i+2]
    vmovupd 8(%r8), %ymm1     # A[i .. i+3]
    vmovupd 16(%r8), %ymm2    # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    subq    $32, %r13
    jg      .Lvec1

.Lscalar_tail1:
    addq    $4, %r13
    je      .Lpass1_done
    # remaining 1..3 elements scalar
    movq    %r13, %rcx
.Lscl1:
    movsd   -8(%r8), %xmm0
    movsd   (%r8), %xmm1
    movsd   8(%r8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscl1

.Lpass1_done:

    # ---------- pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3  for i=1..n-2 ----------
    leaq    (%r12), %r8       # srcB = B
    leaq    (%r11), %r9       # dstA = A

    # first interior element i=1
    movsd   (%r8), %xmm0      # B[0]
    movsd   8(%r8), %xmm1     # B[1]
    movsd   16(%r8), %xmm2    # B[2]
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r9)      # A[1]

    leaq    16(%r8), %r8      # B+2
    leaq    16(%r9), %r9      # A+2
    movq    %r10, %r13
    subq    $2, %r13
    imulq   $8, %r13, %r13    # bytes interior again
    subq    $4, %r13
    jle     .Lscalar_tail2

.Lvec2:
    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    subq    $32, %r13
    jg      .Lvec2

.Lscalar_tail2:
    addq    $4, %r13
    je      .Lpass2_done
    movq    %r13, %rcx
.Lscl2:
    movsd   -8(%r8), %xmm0
    movsd   (%r8), %xmm1
    movsd   8(%r8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscl2

.Lpass2_done:
    decq    %rbp
    jmp     .Louter

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align  8
.LC0:
    .long   0x55555555
    .long   0x3fd55555      # 1.0/3.0 as double

    .section .text
    .size   jacobi1d, .-jacobi1d

