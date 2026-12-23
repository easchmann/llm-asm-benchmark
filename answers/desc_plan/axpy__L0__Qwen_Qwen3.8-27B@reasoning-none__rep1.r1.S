# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# void axpy(long n, double a, const double *x, double *y)
#
# Arguments (System V ABI):
#   %rdi: n
#   %rsi: x pointer
#   %rdx: y pointer
#   %xmm0: a (scalar double)

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Broadcast scalar a to 256-bit vector register %ymm2
    # vbroadcastsd fills all 4 lanes with the scalar
    vbroadcastsd %xmm0, %ymm2

    # Main vector loop: process 4 doubles at a time while n >= 4
    # We use %rdi as the remaining count, decrementing by 4 each iteration
.Lvector_loop:
    cmpq    $4, %rdi
    jl      .Ltail_start

    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1

    # Compute y = a * x + y
    # vfmulpd dst, src1, src2 => dst = src1 * src2
    # We want ymm0 = ymm0 (x) * ymm2 (a)
    vmulpd  %ymm2, %ymm0, %ymm0
    # ymm0 = ymm1 (y) + ymm0 (a*x)
    vaddpd  %ymm1, %ymm0, %ymm0

    # Store result to y
    vmovupd %ymm0, (%rdx)

    # Advance pointers by 32 bytes (4 doubles * 8 bytes)
    addq    $32, %rsi
    addq    $32, %rdx

    # Decrement remaining count by 4
    subq    $4, %rdi

    # Check if we can do another vector iteration
    cmpq    $4, %rdi
    jge     .Lvector_loop

    # Tail loop: process remaining 1-3 elements
.Ltail_start:
    # %rdi holds the number of remaining elements (0, 1, 2, or 3)
    je      .Ldone

.Ltail_loop:
    # Load x[i] and y[i]
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm3

    # y[i] = a * x[i] + y[i]
    # %xmm0 still holds scalar a
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1

    # Store result
    movsd   %xmm1, (%rdx)

    # Advance pointers by 8 bytes
    addq    $8, %rsi
    addq    $8, %rdx

    # Decrement remaining count
    decq    %rdi
    jnz     .Ltail_loop

.Ldone:
    ret
    .size axpy, .-axpy
