        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        // Args (System V):
        //   rdi = n, rsi = m
        //   xmm0 = alpha, xmm1 = beta
        //   rdx = C, rcx = A
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r9           // r9  = n
        mov     %rsi, %r12          // r12 = m
        mov     %rdx, %r13          // r13 = C
        mov     %rcx, %r14          // r14 = A

        test    %r9, %r9
        jle     .Ldone

        vbroadcastsd %xmm1, %ymm2   // ymm2 = {beta,beta,beta,beta}

        // ===== Scale: C[i*n+j] *= beta for j = 0..i =====
        xor     %r15, %r15          // i

.Lscale_i:
        mov     %r15, %rax
        imul    %r9, %rax           // rax = i*n
        lea     (%r13, %rax, 8), %rdi   // rdi  = &C[i][0]
        lea     8(%rdi, %r15, 8), %rbx  // rbx  = &C[i][0] + (i+1)*8 (end)

        // vectorised loop (4 doubles at a time)
.Lscale_ymm:
        lea     32(%rdi), %rsi
        cmp     %rsi, %rbx
        jl      .Lscale_scalar
        vmovupd (%rdi), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%rdi)
        mov     %rsi, %rdi
        jmp     .Lscale_ymm

.Lscale_scalar:
        cmp     %rdi, %rbx
        jle     .Lscale_next
        vmovsd  (%rdi), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdi)
        add     $8, %rdi
        jmp     .Lscale_scalar

.Lscale_next:
        inc     %r15
        cmp     %r9, %r15
        jl      .Lscale_i

        // ===== Rank-k update =====
        xor     %r10, %r10          // k

.Lk_loop:
        cmp     %r12, %r10
        jge     .Ldone

        xor     %r15, %r15          // i

.Li_loop:
        cmp     %r9, %r15
        jge     .Lk_next

        // coeff = alpha * A[i][k]
        mov     %r15, %rax
        imul    %r12, %rax          // i*m
        lea     (%rax, %r10), %rax  // i*m + k
        vmovsd  (%r14, %rax, 8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vbroadcastsd %xmm3, %ymm3   // ymm3 = coeff x4

        // rdi = &C[i][0]
        mov     %r15, %rax
        imul    %r9, %rax
        lea     (%r13, %rax, 8), %rdi

        // rsi = &A[0][k]  (j = 0)
        lea     (%r14, %r10, 8), %rsi

        // r8  = m * 8  (row stride of A along j)
        mov     %r12, %r8
        shl     $3, %r8

        // end pointer for C row
        lea     8(%rdi, %r15, 8), %rbx   // end = &C[i][0] + (i+1)*8

        // vectorised j loop (4 at a time)
        // unroll: load 4 A scalars then update 4 C values
        // Simpler: handle scalar only (strided A); correctness first.

        // scalar j loop
.Lj_loop:
        cmp     %rdi, %rbx
        jle     .Li_next

        vmovsd  (%rsi), %xmm4       // A[j][k]
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  (%rdi), %xmm4, %xmm4
        vmovsd  %xmm4, (%rdi)

        add     $8, %rdi
        add     %r8, %rsi
        jmp     .Lj_loop

.Li_next:
        inc     %r15
        jmp     .Li_loop

.Lk_next:
        inc     %r10
        jmp     .Lk_loop

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   syrk, .-syrk
