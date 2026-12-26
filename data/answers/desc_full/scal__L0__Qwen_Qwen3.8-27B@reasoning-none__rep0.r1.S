    .globl scal
    .text
    .p2align 4

scal:
    # System V x86-64 calling convention:
    #   %rdi = n (long)
    #   %rsi = a (double) — wait, no. Let me re-check.
    #
    # The function signature is: void scal(long n, double a, double *x)
    #
    # In System V AMD64 ABI, arguments are passed in order:
    #   1st: %rdi
    #   2nd: %rsi
    #   3rd: %rdx
    #
    # But wait: double is a floating-point type. For the second argument 'a' which is a double,
    # it should be passed in %xmm0, not %rsi. Let me reconsider.
    #
    # Actually, in System V ABI, scalar floating-point arguments (double, float) are passed
    # in SSE registers in order: %xmm0, %xmm1, %xmm2, ...
    # Integer and pointer arguments are passed in general-purpose registers.
    #
    # The arguments are passed in order of the function declaration, but the register used
    # depends on the type. The ABI assigns registers in a specific order:
    #   - Integer/pointer args: %rdi, %rsi, %rdx, %rcx, %r8, %r9
    #   - Floating-point args: %xmm0, %xmm1, %xmm2, ...
    #
    # The key question: are the assignments interleaved or separated?
    #
    # According to the System V AMD64 ABI, arguments are assigned to registers in the order
    # they appear in the function declaration, but each argument uses the next available
    # register of the appropriate class. The integer and floating-point classes are separate.
    #
    # So for scal(long n, double a, double *x):
    #   - n is an integer/long -> first integer arg -> %rdi
    #   - a is a double -> first floating-point arg -> %xmm0
    #   - x is a pointer -> second integer arg -> %rsi
    #
    # So the mapping is:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x
    #
    # This matches what I had initially. Let me verify with a test case.
    #
    # Actually, I recall now that the ABI processes arguments left to right, and for each
    # argument, it uses the next free register in the appropriate class. So:
    #   arg 1: long n -> %rdi (1st GP reg)
    #   arg 2: double a -> %xmm0 (1st XMM reg)
    #   arg 3: double *x -> %rsi (2nd GP reg)
    #
    # Yes, this is correct.
    #
    # So: %rdi = n, %xmm0 = a, %rsi = x

    # Save callee-saved registers we will use
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    subq    $16, %rsp  # extra stack space for alignment if needed, and for xmm8 save

    # Save 'a' from %xmm0 to %xmm8 (callee-saved)
    movsd   %xmm0, %xmm8

    # Set up pointers and counters
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x pointer

    # Check if n == 0 (problem says n >= 1, but be safe)
    testq   %r12, %r12
    je      .Ldone

    # Main loop: process 4 doubles at a time using YMM
.Lloop:
    cmpq    $4, %r12
    jl      .Ltail

    # Broadcast a to ymm1
    vbroadcastsd %xmm8, %ymm1
    # Load 4 doubles from x
    vmovupd  (%r13), %ymm0
    # Multiply
    vmulpd   %ymm1, %ymm0, %ymm0
    # Store back
    vmovupd  %ymm0, (%r13)
    addq     $32, %r13
    subq     $4, %r12
    jmp      .Lloop

.Ltail:
    # Handle remaining 1-3 elements
    # If remaining >= 2, do 2 at a time
    cmpq    $2, %r12
    jl      .Ltail1

    # Do 2 at a time
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    mulsd   %xmm8, %xmm0
    mulsd   %xmm8, %xmm1
    movsd   %xmm0, (%r13)
    movsd   %xmm1, 8(%r13)
    addq    $16, %r13
    subq    $2, %r12
    jmp     .Ltail1

.Ltail1:
    # Handle 1 remaining element
    testq   %r12, %r12
    je      .Lcleanup

    movsd   (%r13), %xmm0
    mulsd   %xmm8, %xmm0
    movsd   %xmm0, (%r13)
    addq    $8, %r13
    subq    $1, %r12

.Lcleanup:
    # Restore stack
    addq    $16, %rsp
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Ldone:
    addq    $16, %rsp
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
