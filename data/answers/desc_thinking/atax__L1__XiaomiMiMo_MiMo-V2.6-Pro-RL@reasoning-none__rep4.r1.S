        .text
        .globl  atax
        .type   atax, @function

atax:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        // rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
        movq    %rdi, %r12          // r12 = m
        movq    %rsi, %r13          // r13 = n
        movq    %rdx, %r14          // r14 = A
        movq    %rcx, %r15          // r15 = x
        movq    %r8,  %rbx          // rbx = y
        movq    %r9,  %rbp          // rbp = tmp

        // ---- Zero out y (n elements) ----
        // Use SSE2/AVX2 integer ops to zero, then store as doubles.
        movq    %rbx, %rdi          // rdi = y pointer
        movq    %r13, %rcx          // rcx = n
        vpxor   %ymm0, %ymm0, %ymm0

        movq    %rcx, %rax
        shrq    $3, %rax            // rax = n / 8
        jz      .Lzero_tail

.Lzero_vec:
        vmovdqu %ymm0, (%rdi)
        vmovdqu %ymm0, 32(%rdi)
        addq    $64, %rdi
        decq    %rax
        jnz     .Lzero_vec

.Lzero_tail:
        movq    %rcx, %rax
        andq    $7, %rax            // remainder = n % 8
        jz      .Lzero_done

.Lzero_scalar8:
        cmpq    $4, %rax
        jl      .Lzero_scalar1
        vmovdqu %xmm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rax
        jz      .Lzero_done

.Lzero_scalar1:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lzero_scalar1

.Lzero_done:

        xorq    %rsi, %rsi          // i = 0

.Lrow_loop:
        cmpq    %r12, %rsi
        jge     .Ldone

        // row_ptr = A + i*n*8
        movq    %rsi, %rdi
        imulq   %r13, %rdi          // rdi = i*n
        leaq    (%r14,%rdi,8), %rdi // rdi = &A[i*n]

        // ===== Compute tmp[i] = sum_j A[i][j] * x[j] =====
        vpxor   %ymm0, %ymm0, %ymm0 // acc0
        vpxor   %ymm1, %ymm1, %ymm1 // acc1

        movq    %r13, %rcx          // rcx = n
        movq    %rcx, %rax
        shrq    $4, %rax            // rax = n / 16
        jz      .Lsum_check8

        movq    %rdi, %r10
        movq    %r15, %r11

.Lsum_vec16:
        vmovups (%r10), %ymm2
        vmovups (%r11), %ymm3
        vfmadd231pd %ymm2, %ymm3, %ymm0

        vmovups 32(%r10), %ymm4
        vmovups 32(%r11), %ymm5
        vfmadd231pd %ymm4, %ymm5, %ymm0

        vmovups 64(%r10), %ymm6
        vmovups 64(%r11), %ymm7
        vfmadd231pd %ymm6, %ymm7, %ymm1

        vmovups 96(%r10), %ymm8
        vmovups 96(%r11), %ymm9
        vfmadd231pd %ymm8, %ymm9, %ymm1

        addq    $128, %r10
        addq    $128, %r11
        decq    %rax
        jnz     .Lsum_vec16

.Lsum_check8:
        vaddpd  %ymm1, %ymm0, %ymm0

        // processed = n & ~15
        movq    %r13, %r10
        andq    $-16, %r10

        movq    %r13, %rax
        andq    $15, %rax           // rax = n % 16
        jz      .Lsum_reduce

        leaq    (%rdi,%r10,8), %rsp_pad // can't use rsp; use another reg
        // Let's compute tail pointers properly
        movq    %r13, %r8
        andq    $-16, %r8           // r8 = processed elements
        leaq    (%rdi,%r8,8), %r9   // &A tail
        leaq    (%r15,%r8,8), %r10  // &x tail

        cmpq    $8, %rax
        jl      .Lsum_tail_scalar

        vmovups (%r9), %ymm2
        vmovups (%r10), %ymm3
        vfmadd231pd %ymm2, %ymm3, %ymm0
        addq    $64, %r9
        addq    $64, %r10
        subq    $8, %rax

.Lsum_tail_scalar:
        testq   %rax, %rax
        jz      .Lsum_reduce

.Lsum_loop:
        vmovsd  (%r9), %xmm2
        vmovsd  (%r10), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %r9
        addq    $8, %r10
        decq    %rax
        jnz     .Lsum_loop

.Lsum_reduce:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovhlps %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        // Store tmp[i]
        vmovsd  %xmm0, (%rbp,%rsi,8)

        // ===== Update y: y[j] += A[i][j] * tmp[i] =====
        vbroadcastsd %xmm0, %ymm2   // ymm2 = [t,t,t,t]

        movq    %r13, %rcx
        movq    %rcx, %rax
        shrq    $3, %rax            // rax = n / 8 (process 8 at a time: 2 ymm)
        jz      .Ly_check4

        movq    %rdi, %r10          // A ptr
        movq    %rbx, %r11          // y ptr

.Ly_vec8:
        vmovups (%r11), %ymm1
        vmovups (%r10), %ymm3
        vfmadd231pd %ymm2, %ymm3, %ymm1
        vmovups %ymm1, (%r11)

        vmovups 32(%r11), %ymm4
        vmovups 32(%r10), %ymm5
        vfmadd231pd %ymm2, %ymm5, %ymm4
        vmovups %ymm4, 32(%r11)

        addq    $64, %r10
        addq    $64, %r11
        decq    %rax
        jnz     .Ly_vec8

.Ly_check4:
        movq    %r13, %rax
        andq    $7, %rax            // rax = n % 8
        jz      .Lrow_next

        movq    %r13, %r8
        andq    $-8, %r8            // processed elements
        leaq    (%rdi,%r8,8), %r10  // A tail ptr
        leaq    (%rbx,%r8,8), %r11  // y tail ptr

        cmpq    $4, %rax
        jl      .Ly_tail_scalar

        vmovups (%r11), %ymm1
        vmovups (%r10), %ymm3
        vfmadd231pd %ymm2, %ymm3, %ymm1
        vmovups %ymm1, (%r11)
        addq    $32, %r10
        addq    $32, %r11
        subq    $4, %rax

.Ly_tail_scalar:
        testq   %rax, %rax
        jz      .Lrow_next

.Ly_loop:
        vmovsd  (%r11), %xmm1
        vmovsd  (%r10), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Ly_loop

.Lrow_next:
        incq    %rsi
        jmp     .Lrow_loop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   atax, .-atax
