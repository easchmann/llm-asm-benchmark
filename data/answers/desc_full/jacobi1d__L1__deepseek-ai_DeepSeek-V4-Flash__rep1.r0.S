    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Arguments:
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B

    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # r8 = n-2  (loop limit i from 1 to n-2)
    mov    %rsi, %r8
    sub    $2, %r8          # r8 = n-2

    # If n <= 2? n>=3 per spec, so loop at least once.
    # If n-2 == 0, skip, but not needed here.

    # Outer loop over tsteps
outer_loop:
    test   %rdi, %rdi
    jz     done
    # first sweep: B[i] = (A[i-1]+A[i]+A[i+1]) / 3, for i=1..n-2
    mov    $1, %r10                     # i=1
    xor    %r11d, %r11d                 # counter for vectorization: use i index
    # We'll vectorize using AVX2, processing 4 doubles at a time
    mov    %r8, %r9                     # r9 = n-2
    shr    $2, %r9                      # number of 4-element blocks
    test   %r9, %r9
    jz     scalar_left_B

    # aligned? A, B are possibly not aligned, but we can use unaligned loads.
    lea    (%rdx), %r13                 # base A
    lea    (%rcx), %r14                 # base B
    mov    $1, %r12                     # i = 1 for vector
    mov    %r9, %r15                    # loop count for vector
B_vec_loop:
    # Load A[i-1], A[i], A[i+1] for i=r12
    movupd  -8(%r13, %r12, 8), %ymm0    # A[i-1] , A[i], A[i+1] for 4 consecutive
    movupd  0(%r13, %r12, 8), %ymm1
    movupd  8(%r13, %r12, 8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  .L_third(%rip), %ymm0, %ymm0   # multiply by 1/3
    vmovupd %ymm0, 0(%r14, %r12, 8)        # store B[i]
    add     $4, %r12
    dec     %r15
    jnz     B_vec_loop

    # leftover for B (i = r12 .. n-2)
scalar_left_B:
    cmp     %r12, %r8
    jg      B_scalar_loop
    jmp     after_B
B_scalar_loop:
    movsd   -8(%rdx, %r12, 8), %xmm0
    addsd   (%rdx, %r12, 8), %xmm0
    addsd   8(%rdx, %r12, 8), %xmm0
    movsd   .L_third(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx, %r12, 8)
    inc     %r12
    cmp     %r8, %r12
    jle     B_scalar_loop

after_B:
    # second sweep: A[i] = (B[i-1]+B[i]+B[i+1])/3, for i=1..n-2
    mov    $1, %r10
    mov    %r8, %r9
    shr    $2, %r9
    test   %r9, %r9
    jz     scalar_left_A

    mov    %rcx, %r13                    # B base
    mov    %rdx, %r14                    # A base
    mov    $1, %r12
    mov    %r9, %r15
A_vec_loop:
    movupd  -8(%r13, %r12, 8), %ymm0    # B[i-1]
    movupd  0(%r13, %r12, 8), %ymm1     # B[i]
    movupd  8(%r13, %r12, 8), %ymm2     # B[i+1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  .L_third(%rip), %ymm0, %ymm0
    vmovupd %ymm0, 0(%r14, %r12, 8)
    add     $4, %r12
    dec     %r15
    jnz     A_vec_loop

scalar_left_A:
    cmp     %r12, %r8
    jg      A_scalar_loop
    jmp     after_A
A_scalar_loop:
    movsd   -8(%rcx, %r12, 8), %xmm0
    addsd   (%rcx, %r12, 8), %xmm0
    addsd   8(%rcx, %r12, 8), %xmm0
    movsd   .L_third(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx, %r12, 8)
    inc     %r12
    cmp     %r8, %r12
    jle     A_scalar_loop

after_A:
    dec     %rdi
    jmp     outer_loop

done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .rodata
.L_third:
    .double 0.33333333333333333333
    .align 32
    .skip 24   # padding to align for ymm loads (but since we use unaligned, not needed)
