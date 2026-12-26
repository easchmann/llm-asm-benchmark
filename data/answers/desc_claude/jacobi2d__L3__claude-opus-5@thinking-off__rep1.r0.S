// jacobi2d: 5-point Jacobi stencil, AVX2, x86-64 System V
//
//   void jacobi2d(long tsteps, long n, double *A, double *B)
//
//   rdi = tsteps, rsi = n, rdx = A, rcx = B

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

jacobi2d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi              // tsteps <= 0 -> nothing to do
        jle     .Ldone
        cmpq    $3, %rsi                // n < 3 -> no interior elements
        jl      .Ldone

        movq    %rdi, %r14              // r14 = tsteps
        movq    %rsi, %r15              // r15 = n
        movq    %rdx, %r12              // r12 = A
        movq    %rcx, %r13              // r13 = B

        vbroadcastsd .Lc02(%rip), %ymm15        // ymm15 = {0.2, 0.2, 0.2, 0.2}

        movq    %r15, %rbp
        shlq    $3, %rbp                // rbp = n*8 = row stride in bytes

.Ltloop:
        movq    %r12, %rdi              // A -> B
        movq    %r13, %rsi
        call    .Lsweep

        movq    %r13, %rdi              // B -> A
        movq    %r12, %rsi
        call    .Lsweep

        decq    %r14
        jnz     .Ltloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

// ---------------------------------------------------------------
// internal sweep (local label, same function body)
//
//   dst[i][j] = 0.2 * ( src[i][j] + src[i][j-1] + src[i][j+1]
//                                 + src[i-1][j] + src[i+1][j] )
//   for 1 <= i <= n-2, 1 <= j <= n-2
//
// in:  rdi = src base, rsi = dst base, r15 = n, rbp = n*8,
//      ymm15 = 0.2 broadcast
// clobbers: rax,rbx,rcx,rdx,rsi,rdi,r8,r9,r10,r11, ymm0-ymm4
// ---------------------------------------------------------------
.Lsweep:
        movq    %r15, %r9
        subq    $2, %r9                 // r9 = n-2 interior columns (>= 1)
        movq    %r15, %r10
        subq    $1, %r10                // r10 = n-1 (exclusive row bound)
        movq    $1, %r8                 // r8 = i = 1

        leaq    (%rdi,%rbp), %rax       // rax = &src[1][0]
        leaq    (%rsi,%rbp), %rdx       // rdx = &dst[1][0]

.Lrow:
        cmpq    %r10, %r8
        jge     .Lsweep_ret

        leaq    8(%rax), %rbx           // cur  = &src[i][1]
        movq    %rbx, %rcx
        subq    %rbp, %rcx              // up   = &src[i-1][1]
        leaq    (%rbx,%rbp), %r11       // down = &src[i+1][1]

        movq    %r9, %rdi               // remaining columns
        leaq    8(%rdx), %rsi           // out  = &dst[i][1]

        cmpq    $4, %rdi
        jl      .Lcol_tail

.Lcol_vec:
        vmovupd (%rbx), %ymm0           // center
        vmovupd -8(%rbx), %ymm1         // left
        vmovupd 8(%rbx), %ymm2          // right
        vmovupd (%rcx), %ymm3           // up
        vmovupd (%r11), %ymm4           // down

        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)

        addq    $32, %rbx
        addq    $32, %rcx
        addq    $32, %r11
        addq    $32, %rsi
        subq    $4, %rdi
        cmpq    $4, %rdi
        jge     .Lcol_vec

.Lcol_tail:
        testq   %rdi, %rdi
        jle     .Lrow_next

.Lcol_scalar:
        vmovsd  (%rbx), %xmm0
        vaddsd  -8(%rbx), %xmm0, %xmm0
        vaddsd  8(%rbx), %xmm0, %xmm0
        vaddsd  (%rcx), %xmm0, %xmm0
        vaddsd  (%r11), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)

        addq    $8, %rbx
        addq    $8, %rcx
        addq    $8, %r11
        addq    $8, %rsi
        decq    %rdi
        jnz     .Lcol_scalar

.Lrow_next:
        addq    %rbp, %rax              // advance to next src row
        addq    %rbp, %rdx              // advance to next dst row
        incq    %r8
        jmp     .Lrow

.Lsweep_ret:
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.Lc02:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
