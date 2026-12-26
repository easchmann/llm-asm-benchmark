# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# void axpy(long n, double a, const double *x, double *y)
#
# Calling convention:
#   rdi = n
#   xmm0 = a (double)
#   rsi = x
#   rdx = y

.text
.globl axpy
.type axpy, @function

axpy:
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    movq    %rsp, %rbp

    # rdi = n, rsi = x, rdx = y, xmm0 = a
    # Save n in r12, x in r13, y in r14
    movq    %rdi, %r12   # r12 = n
    movq    %rsi, %r13   # r13 = x
    movq    %rdx, %r14   # r14 = y
    # xmm0 already has 'a', save it to xmm1 for use in loop
    movsd   %xmm0, %xmm1

    # Check if n == 0
    testq   %r12, %r12
    je      .done

    # We'll use AVX2 for vectorization.
    # Process 4 doubles at a time (32 bytes) using YMM registers.

    # Set up pointers
    movq    %r13, %rax   # rax = x pointer
    movq    %r14, %rcx   # rcx = y pointer
    movq    %r12, %rdx   # rdx = remaining n

    # Save original n for tail
    movq    %r12, %r8    # r8 = original n

    # Round down to multiple of 4
    andq    $~3, %rdx    # rdx = main loop count (multiple of 4)

    # Broadcast 'a' to YMM
    # xmm1 has 'a'. We need to broadcast it to all 4 lanes of a YMM register.
    vmovddup  %xmm1, %xmm2        # xmm2 = [a, a]
    vinsertf128 $1, %xmm2, %ymm2, %ymm2  # ymm2 = [a, a, a, a]

    # Main loop: process 4 doubles at a time
.main_loop:
    testq   %rdx, %rdx
    je      .main_end

    # Load 4 doubles from x (32 bytes)
    vmovupd   (%rax), %ymm3

    # Multiply by a
    vmulpd    %ymm2, %ymm3, %ymm3

    # Load 4 doubles from y
    vmovupd   (%rcx), %ymm4

    # Add
    vaddpd    %ymm4, %ymm3, %ymm3

    # Store back to y
    vmovupd   %ymm3, (%rcx)

    # Advance pointers
    leaq      32(%rax), %rax
    leaq      32(%rcx), %rcx

    # Decrement
    subq      $4, %rdx
    jmp       .main_loop

.main_end:
    # Tail: process up to 3 remaining elements
    # tail_count = r8 % 4

    # Compute tail count
    movq    %r8, %r11
    andq    $3, %r11     # r11 = tail count (0-3)

    # Pointers rax and rcx already point to the tail start position
    # after the main loop

.tail_loop:
    testq   %r11, %r11
    je      .tail_end

    # Load one double from x
    movsd   (%rax), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%rcx), %xmm4
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rcx)

    # Advance pointers
    leaq    8(%rax), %rax
    leaq    8(%rcx), %rcx

    # Decrement
    decq    %r11
    jmp     .tail_loop

.tail_end:
    vzeroupper

.done:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size axpy, .-axpy
