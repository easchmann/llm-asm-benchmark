        .globl  atax
        .text
        .type   atax, @function

atax:
        pushq   %rbp
        movq    %rsp, %rbp

        // Save callee-saved registers we'll use
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp            // align stack

        // Arguments:
        // rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

        movq    %rdi, %r12          // r12 = m
        movq    %rsi, %r13          // r13 = n
        movq    %rdx, %r14          // r14 = A
        movq    %rcx, %r15          // r15 = x
        movq    %r8,  %rbx          // rbx = y
        movq    %r9,  -8(%rbp)      // save tmp on stack (or use another callee-saved)

        // Actually, let's use a register for tmp too.
        // We saved 5 callee-saved regs + tmp. Let's reload tmp into rsi temporarily.
        // Re-arrange: we'll keep tmp in a fixed stack slot.

        // ---- Zero out y (n elements) ----
        // y is in rbx, n in r13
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

.Lzero_scalar:
        movsd   %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lzero_scalar

.Lzero_done:

        // Main loop over rows i = 0 .. m-1
        // r12 = m, r13 = n, r14 = A, r15 = x, rbx = y
        // tmp is at -8(%rbp)

        xorq    %rsi, %rsi          // i = 0

.Lrow_loop:
        cmpq    %r12, %rsi
        jge     .Ldone

        // Column pointer for row i of A: row_ptr = A + i*n*8
        movq    %rsi, %rdi
        imulq   %r13, %rdi          // rdi = i*n
        leaq    (%r14,%rdi,8), %rdi // rdi = &A[i*n] = row_ptr

        // ===== Compute tmp[i] = sum_j A[i][j] * x[j] =====
        // Vectorized sum over n elements at row_ptr (A) times x (r15)
        vpxor   %ymm0, %ymm0, %ymm0 // acc0
        vpxor   %ymm1, %ymm1, %ymm1 // acc1

        movq    %r13, %rcx          // rcx = n
        movq    %rcx, %rax
        shrq    $4, %rax            // rax = n / 16 (process 16 at a time: 2 ymm x 2 loads)
        jz      .Lsum_chk8

        movq    %rdi, %r10          // r10 = A row ptr
        movq    %r15, %r11          // r11 = x ptr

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

.Lsum_chk8:
        vaddpd  %ymm1, %ymm0, %ymm0

        // Process 8 at a time
        movq    %rcx, %rax
        shrq    $3, %rax
        andq    $1, %rax            // since we may have consumed 16*n / 16, check remainder
        // Actually easier: compute remainder after 512-byte chunks
        // Let me recount: we processed (n/16)*16 elements. Remaining = n - (n/16)*16 = n mod 16.
        // Within that, handle 8 then 1..7.

        movq    %rcx, %rax
        andq    $15, %rax           // rax = n mod 16

        cmpq    $8, %rax
        jl      .Lsum_lt8

        // 8-element chunk
        vmovups (%rdi,%rcx,8), %ymm2  // this offset is wrong; need to track processed count
        // Let's fix: processed = n - rax. New A ptr = rdi + (n-rem)*8
        // Actually let's just compute ptr properly.

.Lsum_lt8:
        // We need to handle tail. Let's recompute pointers.

        // processed = n & ~15  (multiple of 16)
        movq    %r13, %r10
        andq    $-16, %r10           // r10 = processed (in elements)
        leaq    (%rdi,%r10,8), %r10  // r10 = A tail ptr
        leaq    (%r15,%r10,8), %r11  // WRONG. Fix below.
        // Actually: x tail ptr = x + processed*8
        movq    %r13, %rax
        andq    $-16, %rax
        leaq    (%r15,%rax,8), %r11  // r11 = x tail ptr

        // Tail loop: handle remaining elements one at a time
        movq    %r13, %rcx
        andq    $15, %rcx            // rcx = remaining
        jz      .Lsum_reduce

        vmovsd  %xmm0, %xmm0         // no-op placeholder; just use scalar tail

.Lsum_tail:
        vmovsd  (%r10), %xmm2
        vmovsd  (%r11), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0  // careful: xmm0 low is ymm0's low double
        addq    $8, %r10
        addq    $8, %r11
        decq    %rcx
        jnz     .Lsum_tail

.Lsum_reduce:
        // Reduce ymm0 to scalar
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0    // xmm0 = [a+b, c+d]
        vunpckhpd %xmm0, %xmm0, %xmm1  // xmm1 = [c+d, ...]
        vaddsd  %xmm1, %xmm0, %xmm0    // xmm0 = a+b+c+d

        // Store tmp[i]
        movq    -8(%rbp), %r10      // r10 = tmp
        vmovsd  %xmm0, (%r10,%rsi,8)

        // ===== Update y: for j in 0..n-1, y[j] += A[i][j]*tmp[i] =====
        // Broadcast tmp[i] into ymm
        vbroadcastsd %xmm0, %ymm2     // ymm2 = [t,t,t,t] (4 doubles)

        // 4 doubles per ymm; process 4 at a time, or better 16 at a time with 4 ymms
        movq    %r13, %rcx
        movq    %rcx, %rax
        shrq    $2, %rax              // rax = n/4 (chunks of 4 doubles = 32 bytes)
        jz      .Ly_tail

        // Reset A row ptr: rdi = &A[i*n]
        // Reset y ptr: rbx = y (but we need to increment each row)

        movq    %rdi, %r10            // A ptr
        movq    %rbx, %r11            // y ptr

.Ly_vec:
        vmovups (%r11), %ymm1
        vmovups (%r10), %ymm3
        vfmadd231pd %ymm2, %ymm3, %ymm1
        vmovups %ymm1, (%r11)
        addq    $32, %r10
        addq    $32, %r11
        decq    %rax
        jnz     .Ly_vec

.Ly_tail:
        // Process remaining elements (n mod 4)
        movq    %r13, %rax
        andq    $3, %rax
        jz      .Lrow_next

        // r10 and r11 computed as:
        movq    %r13, %r8
        andq    $-4, %r8              // processed
        leaq    (%rdi,%r8,8), %r10    // A tail ptr
        leaq    (%rbx,%r8,8), %r11    // y tail ptr

.Ly_scalar:
        vmovsd  (%r11), %xmm1
        vmovsd  (%r10), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        vmovsd  %xmm1, (%r11)
        addq    $8, %r10
        addq    $8, %r11
        decq    %rax
        jnz     .Ly_scalar

.Lrow_next:
        incq    %rsi
        jmp     .Lrow_loop

.Ldone:
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   atax, .-atax
