    .globl axpy
    .text
    .p2align 4

axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # System V AMD64 ABI:
    #   %rdi = n (long)
    #   %xmm0 = a (double)
    #   %rdx = x (const double *)
    #   %rcx = y (double *)

    # Save the values we need across the loop
    movq    %rdi, %rax          # rax = n
    movsd   (%rdx), %xmm1       # We'll handle scalar first for simplicity and correctness
    # Actually, let's just do a straightforward SSE2/AVX2 approach but be careful.

    # Let me rewrite more carefully:
    # We need: n in rax, a in xmm0, x in rdx, y in rcx
    
    # Save registers we'll clobber
    push    %rbx
    push    %rsi
    push    %rdi
    
    movq    %rdx, %rsi          # rsi = x pointer
    # rcx = y pointer
    # rax = n
    # xmm0 = a
    
    testq   %rax, %rax
    je      .Ldone

    # Process using AVX2 for 4 doubles per iteration if possible, 
    # but let's stick with SSE2 for 2 doubles to be safe and simple.
    
    # Main loop: process 2 doubles at a time
    movq    %rax, %rbx          # rbx = remaining count

.Lmain:
    cmpq    $2, %rbx
    jb      .Ltail              # if less than 2, go to tail

    # Process 2 doubles
    movlpd  (%rsi), %xmm2       # xmm2 = x[i], x[i+1]
    movlpd  (%rcx), %xmm3       # xmm3 = y[i], y[i+1]
    mulpd   %xmm0, %xmm2        # xmm2 = a * x
    addpd   %xmm2, %xmm3        # xmm3 = a*x + y
    movlpd  %xmm3, (%rcx)       # store back to y

    addq    $16, %rsi           # x += 16 bytes
    addq    $16, %rcx           # y += 16 bytes
    subq    $2, %rbx            # count -= 2
    jmp     .Lmain

.Ltail:
    # Handle remaining 1 element if count is odd
    testq   $1, %rbx
    jz      .Lcleanup

    # Process 1 double
    movsd   (%rsi), %xmm2       # xmm2 = x[i]
    movsd   (%rcx), %xmm3       # xmm3 = y[i]
    mulsd   %xmm0, %xmm2        # xmm2 = a * x
    addsd   %xmm2, %xmm3        # xmm3 = a*x + y
    movsd   %xmm3, (%rcx)       # store back to y

.Lcleanup:
    popq    %rdi
    popq    %rsi
    popq    %rbx

.Ldone:
    ret
