# axpy: y[i] = a * x[i] + y[i] for i in 0..n-1
# void axpy(long n, double a, const double *x, double *y)
#
# System V ABI:
#   %rdi = n
#   %xmm0 = a
#   %rsi = x
#   %rdx = y

    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Save callee-saved registers we might clobber
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Check if n == 0
    testq   %rdi, %rdi
    je      .Ldone

    # Save n for later
    movq    %rdi, %r12      # r12 = n

    # Handle head: process (n % 4) elements from the beginning scalarly
    # Let rem = n % 4
    movq    %rdi, %rax
    andq    $3, %rax        # rax = n % 4

    # Process rax elements scalarly
    .Lscalar_loop:
    testq   %rax, %rax
    je      .Lvector_start
    vmulsd  (%rsi), %xmm0, %xmm2    # xmm2 = a * x[0]
    vaddsd  (%rdx), %xmm2, %xmm2    # xmm2 = a * x[0] + y[0]
    movsd   %xmm2, (%rdx)           # y[0] = ...
    addq    $8, %rsi                 # x += 8
    addq    $8, %rdx                 # y += 8
    decq    %rax
    jmp     .Lscalar_loop

.Lvector_start:
    # The number of 4-element chunks = (n - (n%4)) / 4
    # We can compute this as (n & ~3) / 4
    movq    %r12, %rax
    andq    $-4, %rax         # rax = n rounded down to multiple of 4
    shrq    $2, %rax          # rax = number of 4-element chunks

    testq    %rax, %rax
    je      .Ldone

    # Broadcast 'a' into a ymm register
    # a is in xmm0. We need to broadcast to all 4 lanes of ymm.
    # Store a to a stack location and broadcast from there.
    subq    $32, %rsp          # space for temp
    movsd   %xmm0, (%rsp)     # store a to stack
    vbroadcastsd (%rsp), %ymm0 # ymm0 = a in all 4 lanes

    .Lvector_loop:
    # Load 4 doubles from x
    vmovupd %ymm1, (%rsi)     # ymm1 = x[0..3]
    # Load 4 doubles from y
    vmovupd %ymm2, (%rdx)     # ymm2 = y[0..3]
    # ymm3 = a * x[0..3]
    vmulpd  %ymm0, %ymm1, %ymm3   # ymm3 = ymm0 * ymm1
    # ymm3 = ymm3 + ymm2
    vaddpd  %ymm2, %ymm3, %ymm3   # ymm3 = ymm3 + ymm2
    # Store back to y
    vmovupd (%rdx), %ymm3
    # Advance pointers
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jnz     .Lvector_loop

    addq    $32, %rsp
    vzeroupper
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",%progbits
