    .globl axpy
    .text
    .p2align 4

axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # arg1: %rdi = n
    # arg2: %xmm0 = a (loaded from memory by caller? No, double is passed in memory or register?)
    # System V AMD64 ABI for x86-64:
    #   long n      -> %rdi
    #   double a    -> %xmm0 (floating point args go in xmm registers, first one in xmm0)
    #   const double *x -> %rdx
    #   double *y   -> %rcx

    movq    %rdi, %rax          # save n
    # %xmm0 already has a
    # %rdx = x
    # %rcx = y

    testq   %rax, %rax
    je      .Ldone

    # We'll loop over elements. 
    # To be safe and simple without assuming AVX2, let's use SSE2 (2 doubles per iteration)
    # or even scalar if we want maximum portability, but requirements say we can use SSE2/AVX/AVX2.
    # Let's do SSE2 with 2 doubles per iteration for efficiency.

    # Save x and y pointers
    movq    %rdx, %rsi          # x -> %rsi (scratch)
    # y is in %rcx

    # Let's process in chunks of 2 doubles (16 bytes) using SSE2
    # n is number of doubles. Let's see if n is even.

    movq    %rax, %rbx          # rbx = remaining count

.Lloop:
    cmpq    $2, %rbx
    jb      .Ltail              # if < 2, go to tail (handle 1 element)

    # Process 2 doubles
    # Load x[i], x[i+1]
    movlpd  (%rsi), %xmm1       # load 2 doubles from x
    # Load y[i], y[i+1]
    movlpd  (%rcx), %xmm2       # load 2 doubles from y
    # Compute a * x
    mulpd   %xmm0, %xmm1        # xmm1 = a * x
    # Add to y
    addpd   %xmm1, %xmm2        # xmm2 = a * x + y
    # Store back to y
    movlpd  %xmm2, (%rcx)

    addq    $16, %rsi           # x += 16
    addq    $16, %rcx           # y += 16
    subq    $2, %rbx            # n -= 2
    jmp     .Lloop

.Ltail:
    # Handle remaining 1 element if n was odd
    testq   $1, %rbx
    jz      .Ldone

    # Load x[i]
    movsd   (%rsi), %xmm1
    # Load y[i]
    movsd   (%rcx), %xmm2
    # Compute
    mulsd   %xmm0, %xmm1
    addsd   %xmm1, %xmm2
    # Store
    movsd   %xmm2, (%rcx)

.Ldone:
    ret
