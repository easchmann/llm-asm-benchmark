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

    # Outer loop over tsteps
outer_loop:
    test   %rdi, %rdi
    jz     done

    # First sweep: B[i] = (A[i-1]+A[i]+A[i+1]) / 3, for i=1..n-2
    # Process in blocks of 4 with vectorization when possible
    mov    $1, %r12                     # i = 1
    
    # Check if we have at least 4 elements to process (i=1,2,3,4)
    mov    %r8, %rax
    sub    $4, %rax                     # if n-2 >= 4, we can do vector
    jl     B_scalar_loop               # jump if less than 4 interior points
    
    # Vector loop processes 4 elements at a time
    mov    %r8, %r13                    # r13 = n-2 = last index
    sub    $4, %r13                     # r13 = n-6 = last full vector start
    add    $1, %r13                     # r13 = n-5, last i for a 4-block

B_vec_loop:
    # Load A[i-1], A[i], A[i+1] for i=r12, r12+1, r12+2, r12+3
    vmovupd -8(%rdx, %r12, 8), %ymm0    # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd  0(%rdx, %r12, 8), %ymm1    # A[i], A[i+1], A[i+2], A[i+3]
    vmovupd  8(%rdx, %r12, 8), %ymm2    # A[i+1], A[i+2], A[i+3], A[i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  .L_third(%rip), %ymm0, %ymm0
    vmovupd %ymm0, 0(%rcx, %r12, 8)     # store B[i] to B[i+3]
    add     $4, %r12
    cmp     %r13, %r12
    jle     B_vec_loop

    # Handle remaining elements (scalar)
B_scalar_loop:
    cmp     %r12, %r8
    jg      B_scalar_body
    jmp     after_B
B_scalar_body:
    movsd   -8(%rdx, %r12, 8), %xmm0
    addsd   (%rdx, %r12, 8), %xmm0
    addsd   8(%rdx, %r12, 8), %xmm0
    movsd   .L_third(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx, %r12, 8)
    inc     %r12
    cmp     %r8, %r12
    jle     B_scalar_body

after_B:
    # Second sweep: A[i] = (B[i-1]+B[i]+B[i+1])/3, for i=1..n-2
    mov    $1, %r12                     # i = 1
    
    # Check if we have at least 4 elements to process
    mov    %r8, %rax
    sub    $4, %rax
    jl     A_scalar_loop
    
    mov    %r8, %r13
    sub    $4, %r13
    add    $1, %r13                     # r13 = n-5

A_vec_loop:
    vmovupd -8(%rcx, %r12, 8), %ymm0    # B[i-1], B[i], B[i+1], B[i+2]
    vmovupd  0(%rcx, %r12, 8), %ymm1    # B[i], B[i+1], B[i+2], B[i+3]
    vmovupd  8(%rcx, %r12, 8), %ymm2    # B[i+1], B[i+2], B[i+3], B[i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  .L_third(%rip), %ymm0, %ymm0
    vmovupd %ymm0, 0(%rdx, %r12, 8)     # store A[i] to A[i+3]
    add     $4, %r12
    cmp     %r13, %r12
    jle     A_vec_loop

A_scalar_loop:
    cmp     %r12, %r8
    jg      A_scalar_body
    jmp     after_A
A_scalar_body:
    movsd   -8(%rcx, %r12, 8), %xmm0
    addsd   (%rcx, %r12, 8), %xmm0
    addsd   8(%rcx, %r12, 8), %xmm0
    movsd   .L_third(%rip), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx, %r12, 8)
    inc     %r12
    cmp     %r8, %r12
    jle     A_scalar_body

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
    .align 8
.L_third:
    .double 0.33333333333333333333
