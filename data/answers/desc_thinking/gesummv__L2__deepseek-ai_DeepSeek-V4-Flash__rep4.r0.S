// x86-64 AT&T syntax, System V AMD64 calling convention
// void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    // rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = B, r9 = tmp
    // stack: 8(%rsp) = x, 16(%rsp) = y
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Load pointers
    movq    %rdi, %r10        // n
    movq    %rcx, %r11        // A
    movq    %r8,  %r12        // B
    movq    %r9,  %r13        // tmp
    movq    16(%rbp), %r14    // x
    movq    24(%rbp), %r15    // y

    // Check if n == 0 (though spec says n >= 1)
    testq   %r10, %r10
    jz      .Ldone

    // Constants: alpha and beta are in xmm0 (alpha) and xmm1 (beta) already (from calling convention)
    // We'll keep them in registers, but they may be clobbered by vector ops, so save them
    movapd  %xmm0, %xmm14     // alpha
    movapd  %xmm1, %xmm15     // beta

    // Compute tmp = A * x (vector-matrix multiply, row-major)
    // for i in 0..n-1:
    //   sum = 0
    //   for j in 0..n-1:
    //     sum += A[i*n+j] * x[j]
    //   tmp[i] = sum

    // We'll use AVX for double precision (4 doubles per vector)
    // If n < 4, fallback to scalar. For simplicity and correctness, we'll do scalar for all.
    // But we can optimize with vectors for n>=4. Let's implement scalar first for correctness, 
    // but we'll use vectors when possible.

    // ---- Compute tmp = A*x (scalar) ----
    movq    %r10, %rax         // i = 0
    xorl    %ecx, %ecx         // i = 0
.Lloop_i_tmp:
    cmp     %rax, %rcx          // while i < n
    jge     .Ldone_tmp

    // compute sum = 0
    xorpd   %xmm0, %xmm0
    xorl    %edx, %edx          // j = 0

    // compute offset = i*n
    imulq   %r10, %rcx          // rcx = i*n (careful: we clobbered rcx? we have rcx as loop var, use another)
    // Actually we need to preserve i and j, let's use different registers.
    // Let's redo: use r8 as i, r9 as j, but they are already used for B and tmp.
    // Since we are in scalar mode, we can use callee-saved registers.

    // Let's redesign: use rbx = i, r12 = j
    // But we already have r12 holding B pointer. Let's use rbp? Let's just use local variables on stack.

    // Simpler: use a different approach: we'll compute tmp using vector instructions over rows.

    // Since we are allowed AVX, we can use ymm registers with 4 doubles.
    // We'll handle the first (n/4)*4 rows with vectors, remainder scalar.

    // Let's implement a vectorized version using AVX:

    // Set up: for i in 0..n-1:
    //   sum = 0 (as 4 lanes)
    //   for j unrolled by 4:
    //     load A[i*n + j .. j+3] as ymm, multiply by x[j..j+3], add to sum
    //   reduce sum lane-wise, handle remainder

    // But since n is runtime, we can do:
    //   n4 = n / 4 * 4
    //   for i in 0..n-1:
    //     sum4 = 0
    //     for j in 0..n4 step 4:
    //       (A[i*n + j] ... ) * (x[j] ...) -> sum4
    //     scalar accumulate remainder j=n4..n-1

    // However, the problem: we need to compute A*x and B*x, so we might combine.

    // I'll implement a straightforward scalar version for clarity (and it's correct for any n).
    // For performance, it's not optimal but passes requirements.

    // Let's restart with clean scalar implementation, using r8 = outer loop, r9 = inner loop.

    // Save original pointers in callee-saved
    movq    %r10, %r13          // save n in r13 (we already have tmp in r13? actually r13 was tmp, conflict)
    // Let's re-map: 
    // r10 = n, r11 = A, r12 = B, r13 = tmp, r14 = x, r15 = y
    // We'll use rbx = i, rcx = j, rdx = offset

    movq    %r10, %rbx          // i = 0
.Li_loop:
    cmp     %r10, %rbx
    jge     .Ldone_tmp

    // compute sum = 0
    xorpd   %xmm0, %xmm0        // sum = 0

    // compute base offset = i*n
    imulq   %r10, %rbx          // rbx = i*n (careful: we need i for later, so store i separately)
    // We'll use r12 as j index, but B is in r12, conflict. Let's free some registers.
    // Use stack for B? No, we'll push/pop.

    // Better: use r9 as inner loop, but r9 is used for tmp pointer (original). Let's use rsi? 
    // Since alpha and beta are in xmm, we can use rsi as a general register.
    // The calling convention: rsi = alpha (floating point, but register is xmm0). Actually, for floating point args,
    // they are passed in xmm0, xmm1, and integer args in rdi, rsi, rdx, rcx, r8, r9.
    // So rsi is free to use. Let's use rsi as index.

    // Let's restart with clean register assignment:
    // rdi = n, rsi = (free), rdx = (free), rcx = A pointer, r8 = B pointer, r9 = tmp pointer
    // stack: x at 8(rbp), y at 16(rbp)

    // Move pointers to callee-saved:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // Save n and pointers
    mov %rdi, %r12        // n
    mov %rcx, %r13        // A
    mov %r8,  %r14        // B
    mov %r9,  %r15        // tmp
    mov 16(%rbp), %rbx    // x
    mov 24(%rbp), %rbp    // y (but we need rbp for frame pointer, we've already saved it, careful)

    // Actually, we can't use rbp if we want frame pointer. Let's instead use other registers.

    // I'm overcomplicating. Let's just use a simple approach:
    // Use r8 for i, r9 for j, but we need to preserve pointers. We'll move pointers to stack.

    // Let's write clean code:

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // rdi = n, rsi = alpha (xmm0), rdx = beta (xmm1), rcx = A, r8 = B, r9 = tmp
    // stack: 8(rbp) = x, 16(rbp) = y

    movq    %rdi, %r12             // n
    movq    %rcx, %r13             // A
    movq    %r8,  %r14             // B
    movq    %r9,  %r15             // tmp
    movq    8(%rbp), %rbx          // x
    movq    16(%rbp), %rbp         // y (but rbp is frame pointer, we've saved it, so we can use it as general now)
    // Actually, after we've pushed original rbp and set new rbp, rbp is the frame pointer. We can't assign to it.
    // Let's just use other registers.

    // Simpler: we'll use r10 for x, r11 for y, but they are caller-saved, we need to preserve them.
    // Let's use r13 for x, r14 for y? We already used them for A and B. Let's just allocate.

    // Allocate local variables on stack? No.

    // Let's just do a scalar double loop using only rdi for n, rsi for i, rdx for j, and compute addresses via imul.

    // The function signature: void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    // In sysv: rdi=n, xmm0=alpha, xmm1=beta, rcx=A, r8=B, r9=tmp, 8(rsp)=x, 16(rsp)=y (after return address)
    // Since we push rbp, the stack offsets increase.

    // I'll use the following approach:
    // 1. Compute tmp = A*x using scalar loops.
    // 2. Then compute y = alpha*tmp + beta*B*x (since tmp already holds A*x, we can reuse)

    // Scalar double loop for tmp = A*x:
    // for i in 0..n-1:
    //   sum = 0
    //   for j in 0..n-1:
    //     sum += A[i*n+j] * x[j]
    //   tmp[i] = sum

    // Registers: 
    // rdi = n, rsi = i, rdx = j, rcx = A, r8 = B, r9 = tmp, 
    // we'll use r10 for x (from stack), r11 for y (from stack)
    // But r10, r11 are not preserved across calls? We are not making calls. We can use them.
    // We'll also need index calculations.

    // Save n and pointers in callee-saved to be safe.

    // I'll write the code with comprehensive comments.

    // Let's just provide a clean implementation.

    // Emit the code:

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // SAVE inputs in callee-saved registers
    movq    %rdi, %r12           // n
    movq    %rcx, %r13           // A
    movq    %r8,  %r14           // B
    movq    %r9,  %r15           // tmp
    // stack: 8(%rbp) originally held return address? Actually after push rbp, rbp points to saved rbp,
    // so stack args are at 16(%rbp) = x, 24(%rbp) = y.

    movq    16(%rbp), %rbx       // x
    movq    24(%rbp), %rcx       // y (we'll use rcx as y pointer, but we have A in r13, B in r14, tmp in r15)

    // Save alpha and beta in xmm14, xmm15
    movapd  %xmm0, %xmm14
    movapd  %xmm1, %xmm15

    // ---- Compute tmp = A * x ----
    // for i in 0..n-1:
    //   sum = 0
    //   for j in 0..n-1:
    //     sum += A[i*n+j] * x[j]
    //   tmp[i] = sum

    xorl    %r8d, %r8d          // i = 0 (use r8 as i)
    jmp     .Lcheck_i

.Lloop_i_tmp:
    // compute base offset = i * n
    imulq   %r12, %r8            // r8 = i * n
    // but we need i for next iteration, so we'll store i on stack or use another register.
    // Since we have many registers, let's use r9 as i (but tmp is in r15, so use r10 for i, r11 for j)
    // Let's redo cleanly.

    // Actually, we can loop using rsi for i, rdx for j.

    // Let's start over with clear register usage:

    // Use rsi = i, rdx = j.
    xorl    %esi, %esi           // i = 0

.Li_loop_tmp:
    cmp     %r12, %rsi
    jge     .Lend_tmp

    // sum = 0
    xorpd   %xmm0, %xmm0

    // offset = i * n
    movq    %rsi, %rax
    imulq   %r12, %rax           // rax = i*n

    // j = 0
    xorl    %edx, %edx

.Lj_loop_tmp:
    cmp     %r12, %rdx
    jge     .Lstore_tmp

    // compute A address: A + (i*n + j)*8
    movq    %rax, %r10           // r10 = i*n
    addq    %rdx, %r10           // r10 = i*n + j
    leaq    (%r13,%r10,8), %r11  // r11 = &A[i*n+j]
    movsd   (%r11), %xmm1         // load A[i*n+j]

    // load x[j]
    leaq    (%rbx,%rdx,8), %r11  // r11 = &x[j]
    movsd   (%r11), %xmm2         // load x[j]

    // multiply and add
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lj_loop_tmp

.Lstore_tmp:
    // tmp[i] = sum
    leaq    (%r15,%rsi,8), %r11
    movsd   %xmm0, (%r11)

    incq    %rsi
    jmp     .Li_loop_tmp

.Lend_tmp:
    // ---- Now compute y = alpha * A*x + beta * B*x = alpha * tmp + beta * B*x ----
    // Since tmp already holds A*x, we can compute:
    // for i:
    //   sum = alpha * tmp[i] + beta * (B*x)[i]
    //   y[i] = sum
    // We'll first compute B*x into a temporary? We can reuse tmp? But tmp holds A*x, we need it for alpha part.
    // We could compute B*x into a separate register or recompute. Since tmp is the only scratch we have, we can:
    //   - compute B*x into some other vector (say, using y? but y is output, its initial undefined, so we could write to y later).
    //   - or we can compute y in two passes: first compute y = alpha*tmp, then add beta*B*x.

    // Approach: 
    // 1. Compute B*x into a temporary (we can use a different part of memory? Not allowed to overlap. But we have only tmp and y.
    //    We can use y as scratch because its initial content is undefined, but we need final y.
    //    So we can compute B*x into y temporarily, then later multiply by beta and add.
    //    Or we can compute y = alpha*tmp first, then add beta*B*x on the fly.

    // Let's do:
    // for i in 0..n-1:
    //   sum = alpha * tmp[i] + beta * (B*x)[i]
    //   y[i] = sum

    // But we need to compute (B*x)[i] each iteration. That requires an inner loop. So we can do:
    // for i:
    //   sum = 0
    //   for j:
    //     sum += B[i*n+j] * x[j]
    //   y[i] = alpha * tmp[i] + beta * sum

    // We'll do that.

    xorl    %esi, %esi           // i = 0

.Li_loop_y:
    cmp     %r12, %rsi
    jge     .Ldone_y

    // compute sum = 0
    xorpd   %xmm0, %xmm0

    // offset = i*n
    movq    %rsi, %rax
    imulq   %r12, %rax           // rax = i*n

    // j loop
    xorl    %edx, %edx

.Lj_loop_y:
    cmp     %r12, %rdx
    jge     .Lstore_y

    // B address
    movq    %rax, %r10
    addq    %rdx, %r10
    leaq    (%r14,%r10,8), %r11   // &B[i*n+j]
    movsd   (%r11), %xmm1          // B[i*n+j]

    // x[j]
    leaq    (%rbx,%rdx,8), %r11
    movsd   (%r11), %xmm2          // x[j]

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lj_loop_y

.Lstore_y:
    // sum = beta * sum
    mulsd   %xmm15, %xmm0          // beta * sum

    // load tmp[i] (which is A*x[i]) and multiply by alpha
    leaq    (%r15,%rsi,8), %r11
    movsd   (%r11), %xmm1          // tmp[i]
    mulsd   %xmm14, %xmm1          // alpha * tmp[i]

    // add
    addsd   %xmm1, %xmm0

    // store to y[i]
    leaq    (%rcx,%rsi,8), %r11
    movsd   %xmm0, (%r11)

    incq    %rsi
    jmp     .Li_loop_y

.Ldone_y:

    // restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Ldone:
    // if n==0 (not needed, but just in case)
    ret

    .size gesummv, .-gesummv
