    .text
    .globl jacobi1d
    .type jacobi1d, @function

// void jacobi1d(long tsteps, long n, double *A, double *B)
// rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    // Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // n-2 interior elements count (n >= 3)
    lea     -2(%rsi), %r9           // r9 = n - 2 = interior count
    // pointers to interior start: A+1, B+1
    lea     8(%rdx), %r10           // r10 = A+1
    lea     8(%rcx), %r11           // r11 = B+1

    // Unrolled processing for tsteps loop
    xor     %r12, %r12              // r12 = step counter (0 .. tsteps-1)
    test    %rdi, %rdi
    jz      .Ldone

.Lloop_tsteps:
    // -------------------------------------------------
    // Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    // We process 4 doubles per iteration using AVX.
    // -------------------------------------------------
    mov     %r10, %rax              // rax = ptr to A interior
    mov     %r11, %rbx              // rbx = ptr to B interior
    mov     %r9, %r8                // r8 = interior count
    shr     $2, %r8                 // number of 4-element chunks
    test    %r8, %r8
    jz      .Lno_vec1

    // Load 1.0/3.0 constant
    movsd   .Lone_third(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm14     // ymm14 = {1/3, 1/3, 1/3, 1/3}

    xor     %ecx, %ecx              // index offset = 0

.Lvec_loop1:
    // Load A[i-1], A[i], A[i+1] for 4 elements
    vmovupd (%rax,%rcx,8), %ymm0    // A[i-1]
    vmovupd 8(%rax,%rcx,8), %ymm1   // A[i]
    vmovupd 16(%rax,%rcx,8), %ymm2  // A[i+1]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm4     // sum = A[i-1]+A[i]+A[i+1]
    vmulpd  %ymm14, %ymm4, %ymm5    // sum / 3
    vmovupd %ymm5, (%rbx,%rcx,8)    // store B[i]
    add     $4, %rcx
    dec     %r8
    jnz     .Lvec_loop1

.Lno_vec1:
    // Handle remaining 1-3 elements (scalar)
    mov     %r9, %r8
    and     $3, %r8
    jz      .Ldone_step1
    lea     (%rax,%rcx,8), %rax     // adjust pointers
    lea     (%rbx,%rcx,8), %rbx

.Lscalar_loop1:
    movsd   (%rax), %xmm0           // A[i-1]
    addsd   8(%rax), %xmm0
    addsd   16(%rax), %xmm0
    divsd   .Lthree(%rip), %xmm0
    movsd   %xmm0, (%rbx)
    add     $8, %rax
    add     $8, %rbx
    dec     %r8
    jnz     .Lscalar_loop1

.Ldone_step1:

    // -------------------------------------------------
    // Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    // -------------------------------------------------
    mov     %r11, %rax              // rax = ptr to B interior (already updated)
    mov     %r10, %rbx              // rbx = ptr to A interior
    mov     %r9, %r8
    shr     $2, %r8
    test    %r8, %r8
    jz      .Lno_vec2

    xor     %ecx, %ecx

.Lvec_loop2:
    vmovupd (%rax,%rcx,8), %ymm0    // B[i-1]
    vmovupd 8(%rax,%rcx,8), %ymm1   // B[i]
    vmovupd 16(%rax,%rcx,8), %ymm2  // B[i+1]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm4
    vmulpd  %ymm14, %ymm4, %ymm5
    vmovupd %ymm5, (%rbx,%rcx,8)
    add     $4, %rcx
    dec     %r8
    jnz     .Lvec_loop2

.Lno_vec2:
    mov     %r9, %r8
    and     $3, %r8
    jz      .Ldone_step2
    lea     (%rax,%rcx,8), %rax
    lea     (%rbx,%rcx,8), %rbx

.Lscalar_loop2:
    movsd   (%rax), %xmm0
    addsd   8(%rax), %xmm0
    addsd   16(%rax), %xmm0
    divsd   .Lthree(%rip), %xmm0
    movsd   %xmm0, (%rbx)
    add     $8, %rax
    add     $8, %rbx
    dec     %r8
    jnz     .Lscalar_loop2

.Ldone_step2:

    inc     %r12
    cmp     %rdi, %r12
    jl      .Lloop_tsteps

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.section .rodata
.align 8
.Lone_third:
    .double 0.3333333333333333
.Lthree:
    .double 3.0
.Lend:
.size jacobi1d, .Lend - jacobi1d
