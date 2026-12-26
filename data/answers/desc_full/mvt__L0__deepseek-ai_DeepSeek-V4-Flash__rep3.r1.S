        .text
        .globl  mvt
        .type   mvt, @function

// void mvt(long n, double *x1, double *x2, 
//          const double *y_1, const double *y_2, const double *A)
// rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r10              // n
        test    %r10, %r10
        jle     .Ldone

        // ---- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----
        xor     %r12, %r12              // i = 0
.Louter1:
        cmp     %r10, %r12
        jge     .Lafter1

        // row base = A + i*n
        mov     %r12, %r13
        imul    %r10, %r13
        lea     (%r9, %r13, 8), %r13

        vxorpd  %ymm0, %ymm0, %ymm0    // accumulator = 0.0
        xor     %r14, %r14              // j = 0

.Linner1:
        cmp     %r10, %r14
        jge     .Linner1_done

        // remaining = n - j
        mov     %r10, %rax
        sub     %r14, %rax
        cmp     $4, %rax
        jl      .Lscalar1

        // vectorized 4 at a time
        vmovupd (%r13, %r14, 8), %ymm1   // A[i*n+j .. j+3]
        vmovupd (%rcx, %r14, 8), %ymm2   // y_1[j .. j+3]
        vfmadd231pd %ymm2, %ymm1, %ymm0
        add     $4, %r14
        jmp     .Linner1

.Lscalar1:
        movsd   (%r13, %r14, 8), %xmm1
        movsd   (%rcx, %r14, 8), %xmm2
        vfmadd231sd %xmm2, %xmm1, %xmm0
        inc     %r14
        jmp     .Linner1

.Linner1_done:
        // horizontally add ymm0 (4 doubles) -> xmm0[0]
        vhaddpd %ymm0, %ymm0, %ymm0
        vhaddpd %ymm0, %ymm0, %ymm0
        vmovsd  %xmm0, (%rsi, %r12, 8)   // x1[i] += acc
        vzeroupper

        inc     %r12
        jmp     .Louter1

.Lafter1:

        // ---- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----
        xor     %r12, %r12              // i = 0
.Louter2:
        cmp     %r10, %r12
        jge     .Ldone

        vxorpd  %xmm0, %xmm0, %xmm0    // scalar accumulator for this row
        xor     %r14, %r14              // j = 0

.Linner2:
        cmp     %r10, %r14
        jge     .Linner2_done

        // compute A[j*n + i]
        mov     %r14, %rax
        imul    %r10, %rax
        add     %r12, %rax
        vmovsd  (%r9, %rax, 8), %xmm1   // A[j*n+i]
        vmovsd  (%r8, %r14, 8), %xmm2   // y_2[j]
        vfmadd231sd %xmm2, %xmm1, %xmm0

        inc     %r14
        jmp     .Linner2

.Linner2_done:
        vmovsd  %xmm0, (%rdx, %r12, 8)  // x2[i] += acc
        vzeroupper

        inc     %r12
        jmp     .Louter2

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mvt, .-mvt
