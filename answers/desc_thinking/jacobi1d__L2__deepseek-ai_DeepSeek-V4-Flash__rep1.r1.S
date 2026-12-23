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
    sub     $8, %rsp            # align stack to 16 bytes

    # tsteps counter in rbx
    mov     %rdi, %rbx

    # n-2 (last interior index) in r12
    lea     -2(%rsi), %r12

    # If n-2 < 4, scalar only
    cmp     $4, %r12
    jl      .Lscalar_start

    # Vectorized main loop for each tstep
    # We'll loop over tsteps
.Ltstep_loop:
    # r13 = n-5 (last starting index for vector chunk of 4)
    mov     %r12, %r13
    sub     $3, %r13
    mov     $1, %r14            # current i

.Lvector_loop:
    # Phase 1: B[i..i+3] = (A[i-1..i+2] + A[i..i+3] + A[i+1..i+4]) / 3
    vmovupd -8(%rdx,%r14,8), %ymm0   # A[i-1..i+2]
    vmovupd (%rdx,%r14,8), %ymm1     # A[i..i+3]
    vmovupd 8(%rdx,%r14,8), %ymm2    # A[i+1..i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  .Lone_third(%rip), %ymm3, %ymm0
    vmovupd %ymm0, (%rcx,%r14,8)    # store B[i..i+3]

    # Phase 2: A[i..i+3] = (B[i-1..i+2] + B[i..i+3] + B[i+1..i+4]) / 3
    vmovupd -8(%rcx,%r14,8), %ymm1   # B[i-1..i+2]
    vmovupd (%rcx,%r14,8), %ymm2     # B[i..i+3]
    vmovupd 8(%rcx,%r14,8), %ymm3    # B[i+1..i+4]
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  .Lone_third(%rip), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r14,8)    # store A[i..i+3]

    add     $4, %r14
    cmp     %r13, %r14
    jle     .Lvector_loop

    # Scalar remainder from r14 to n-2
    jmp     .Lscalar_after_vector

.Lscalar_start:
    mov     $1, %r14

.Lscalar_after_vector:
    cmp     %r12, %r14
    jg      .Lnext_tstep

.Lscalar_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movsd   -8(%rdx,%r14,8), %xmm0
    addsd   (%rdx,%r14,8), %xmm0
    addsd   8(%rdx,%r14,8), %xmm0
    mulsd   .Lone_third_scalar(%rip), %xmm0
    movsd   %xmm0, (%rcx,%r14,8)

    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movsd   -8(%rcx,%r14,8), %xmm0
    addsd   (%rcx,%r14,8), %xmm0
    addsd   8(%rcx,%r14,8), %xmm0
    mulsd   .Lone_third_scalar(%rip), %xmm0
    movsd   %xmm0, (%rdx,%r14,8)

    inc     %r14
    cmp     %r12, %r14
    jle     .Lscalar_loop

.Lnext_tstep:
    dec     %rbx
    jnz     .Ltstep_loop
    jmp     .Ldone

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
.size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
.Lone_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
.Lone_third_scalar:
    .double 0.33333333333333333333
    .section .note.GNU-stack,"",@progbits
