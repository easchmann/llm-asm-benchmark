    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save arguments
    mov     %rdi, %r15        # r15 = tsteps
    mov     %rsi, %r12        # r12 = n

    # Precompute constants: 1/3 as double
    movsd   .Lone_third(%rip), %xmm15   # xmm15 = 1/3

    # n-2 inner elements
    mov     %r12, %r8
    sub     $2, %r8           # r8 = n-2

.Louter_loop:
    test    %r15, %r15
    jz      .Ldone

    # === Phase 1: compute B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 ===
    mov     $1, %r14          # i = 1
.LB_scalar:
    cmp     %r8, %r14         # i > n-2 ?
    jg      .LB_done

    # Load A[i-1], A[i], A[i+1]
    movsd   -8(%rdx,%r14,8), %xmm0   # A[i-1]
    addsd   (%rdx,%r14,8), %xmm0     # + A[i]
    addsd   8(%rdx,%r14,8), %xmm0    # + A[i+1]
    mulsd   %xmm15, %xmm0            # / 3
    movsd   %xmm0, (%rcx,%r14,8)     # B[i]

    inc     %r14
    jmp     .LB_scalar

.LB_done:

    # === Phase 2: compute A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 ===
    mov     $1, %r14          # i = 1
.LA_scalar:
    cmp     %r8, %r14         # i > n-2 ?
    jg      .LA_done

    # Load B[i-1], B[i], B[i+1]
    movsd   -8(%rcx,%r14,8), %xmm0   # B[i-1]
    addsd   (%rcx,%r14,8), %xmm0     # + B[i]
    addsd   8(%rcx,%r14,8), %xmm0    # + B[i+1]
    mulsd   %xmm15, %xmm0            # / 3
    movsd   %xmm0, (%rdx,%r14,8)     # A[i]

    inc     %r14
    jmp     .LA_scalar

.LA_done:

    dec     %r15
    jmp     .Louter_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.Lone_third:
    .double 0.3333333333333333

# Place the size directive in the same section as the function
.section .text
.L_end:
    .size   jacobi1d, .L_end - jacobi1d
