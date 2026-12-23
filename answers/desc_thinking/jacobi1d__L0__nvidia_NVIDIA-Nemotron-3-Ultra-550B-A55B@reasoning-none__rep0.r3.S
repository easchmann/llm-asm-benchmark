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

    # precompute interior element count (n-2)
    movq    %r10, %r13
    subq    $2, %r13          # r13 = n-2 (interior count)
    testq   %r13, %r13
    jle     .Lend             # n < 3, nothing to do (should not happen per spec)

    # broadcast 1/3 to ymm15
    vbroadcastsd .LC0(%rip), %ymm15

.Louter:
    testq   %rbp, %rbp
    jle     .Lend

    # ---------- pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3  for i=1..n-2 ----------
    movq    %r11, %r8         # src = A
    movq    %r12, %r9         # dst = B
    movq    %r13, %rcx        # count = n-2

    # handle first interior element (i=1) scalar
    movsd   (%r8), %xmm0      # A[0]
    addsd   8(%r8), %xmm0     # + A[1]
    addsd   16(%r8), %xmm0    # + A[2]
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, 8(%r9)     # B[1]

    # setup for vector loop starting at i=2
    addq    $16, %r8          # A+2
    addq    $16, %r9          # B+2
    subq    $1, %rcx          # processed i=1
    jle     .Lpass1_done

    # vector loop: process 4 elements per iteration (i, i+1, i+2, i+3)
    # loads A[i-1..i+2], A[i..i+3], A[i+1..i+4]
.Lvec1:
    cmpq    $4, %rcx
    jl      .Lscalar_tail1

    vmovupd (%r8), %ymm0      # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd 8(%r8), %ymm1     # A[i], A[i+1], A[i+2], A[i+3]
    vmovupd 16(%r8), %ymm2    # A[i+1], A[i+2], A[i+3], A[i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)      # store B[i..i+3]

    addq    $32, %r8          # advance 4 elements (32 bytes)
    addq    $32, %r9
    subq    $4, %rcx
    jmp     .Lvec1

.Lscalar_tail1:
    testq   %rcx, %rcx
    jle     .Lpass1_done
.Lscl1:
    movsd   -8(%r8), %xmm0    # A[i-1]
    addsd   (%r8), %xmm0      # + A[i]
    addsd   8(%r8), %xmm0     # + A[i+1]
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, (%r9)      # B[i]
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jnz     .Lscl1

.Lpass1_done:

    # ---------- pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3  for i=1..n-2 ----------
    movq    %r12, %r8         # src = B
    movq    %r11, %r9         # dst = A
    movq    %r13, %rcx        # count = n-2

    # handle first interior element (i=1) scalar
    movsd   (%r8), %xmm0      # B[0]
    addsd   8(%r8), %xmm0     # + B[1]
    addsd   16(%r8), %xmm0    # + B[2]
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, 8(%r9)     # A[1]

    # setup for vector loop starting at i=2
    addq    $16, %r8          # B+2
    addq    $16, %r9          # A+2
    subq    $1, %rcx          # processed i=1
    jle     .Lpass2_done

.Lvec2:
    cmpq    $4, %rcx
    jl      .Lscalar_tail2

    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)

    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rcx
    jmp     .Lvec2

.Lscalar_tail2:
    testq   %rcx, %rcx
    jle     .Lpass2_done
.Lscl2:
    movsd   -8(%r8), %xmm0
    addsd   (%r8), %xmm0
    addsd   8(%r8), %xmm0
    mulsd   .LC0(%rip), %xmm0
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
