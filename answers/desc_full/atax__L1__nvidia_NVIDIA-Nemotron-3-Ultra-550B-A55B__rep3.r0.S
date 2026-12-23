.section .text
.global atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
atax:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers for preservation across loops
    movq    %rdi, %r10        # r10 = m
    movq    %rsi, %r11        # r11 = n
    movq    %rdx, %r12        # r12 = A
    movq    %rcx, %r13        # r13 = x
    movq    %r8,  %r14        # r14 = y
    movq    %r9,  %r15        # r15 = tmp

    # Zero y array (n elements)
    vxorpd  %ymm0, %ymm0, %ymm0       # zero vector
    movq    %r11, %rax                # rax = n
    shrq    $2, %rax                  # rax = n/4 (number of full vectors)
    testq   %rax, %rax
    jz      .Lzero_remainder
    movq    %r14, %rdi                # rdi = y (destination)
.Lzero_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .Lzero_vec
.Lzero_remainder:
    movq    %r11, %rax
    andq    $3, %rax                  # rax = n % 4
    testq   %rax, %rax
    jz      .Lrow_loop_start
    movq    %r14, %rdi                # rdi = y
    addq    %r11, %rax                # rax = n + (n%4) ??? better: compute address of remainder
    # Actually, we already advanced rdi by (n/4)*32 bytes. So rdi points to the remainder start.
    # But we used a copy in rdi. Let's recompute: we can just use r14 + (n/4)*32.
    # Simpler: do scalar stores from original y.
    movq    %r14, %rdi
    leaq    (%rdi,%r11,8), %rdx       # rdx = y + n (end)
    subq    %rax, %rdx                # rdx = y + n - remainder = start of remainder
    movq    %rdx, %rdi                # rdi = start of remainder
.Lzero_scalar:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     .Lzero_scalar

.Lrow_loop_start:
    # Loop over rows i = 0 .. m-1
    xorq    %rax, %rax                # rax = i (row index)
    testq   %r10, %r10
    jz      .Ldone

.Lrow_loop:
    # Compute tmp[i] = dot(A[i], x)
    # r12 = A, r13 = x, r11 = n
    leaq    (%r12,%rax,8), %rbx       # rbx = A + i*n (since each row has n elements, but A is row-major: A[i*n + j])
    # Actually A is row-major: element (i,j) at A[i*n + j]. So row i starts at A + i*n*8.
    # We have rax = i. So row start = r12 + rax * r11 * 8.
    imulq   %r11, %rax                # rax = i * n
    leaq    (%r12,%rax,8), %rbx       # rbx = A + i*n*8 = start of row i
    # Restore rax for later use as i? We'll keep i in another register.
    # Let's use rbp for i.
    movq    %rax, %rbp                # rbp = i * n (offset in elements)
    # But we need i for tmp index. tmp[i] is at r15 + i*8.
    # We have original i in? We lost it. Let's keep i in a register.
    # Better: use rbx for row pointer, and keep i in rdx? But rdx is not callee-saved.
    # We have many registers. Let's use rdx for i (caller-saved, but we don't call functions).
    # Actually we can use rax for i, and compute row pointer each iteration.
    # Let's restructure: keep i in rax.
    # We'll recompute row pointer each iteration: row = A + i * n * 8.
    # But multiplication each iteration is okay.

    # Let's restart row loop with rax = i.
    # We'll jump to a label that uses rax as i.

    # We'll do the dot product with vectorization.

    # Initialize dot product accumulator
    vxorpd  %ymm1, %ymm1, %ymm1       # ymm1 = 0 (accumulator for 4 doubles)
    vxorpd  %ymm2, %ymm2, %ymm2       # ymm2 = 0 (second accumulator for unrolling? optional)

    # Vectorized dot product: process 4 doubles per iteration (AVX2 256-bit = 4 doubles)
    movq    %r11, %rcx                # rcx = n
    shrq    $2, %rcx                  # rcx = n/4
    testq   %rcx, %rcx
    jz      .Ldot_remainder

    # r13 = x, rbx = row (A + i*n*8)
    # We'll load 4 from row and 4 from x, multiply, add to ymm1.
.Ldot_vec:
    vmovupd (%rbx), %ymm3             # load 4 elements from A row
    vmovupd (%r13), %ymm4             # load 4 elements from x
    vmulpd  %ymm4, %ymm3, %ymm3       # ymm3 = A * x
    vaddpd  %ymm3, %ymm1, %ymm1       # accumulate
    addq    $32, %rbx                 # advance row pointer by 4 doubles (32 bytes)
    addq    $32, %r13                 # advance x pointer
    decq    %rcx
    jnz     .Ldot_vec

    # Horizontal sum of ymm1 to get scalar dot product
    # ymm1 = [a3, a2, a1, a0] (high to low)
    vextractf128 $1, %ymm1, %xmm3     # xmm3 = high 128 bits (a3, a2)
    vaddpd  %xmm3, %xmm1, %xmm1       # xmm1 = [a1+a3, a0+a2]
    vperm2f128  $1, %ymm1, %ymm1, %ymm3  # ymm3 = [a1+a3, a0+a2, a1+a3, a0+a2]? Actually vperm2f128 with $1 swaps halves.
    # Better: use vhaddpd
    vhaddpd %xmm1, %xmm1, %xmm1       # xmm1 = [a0+a2+a1+a3, a0+a2+a1+a3]
    vmovsd  %xmm1, (%r15,%rax,8)      # store tmp[i] = dot product

    # Now we need to restore x pointer (r13) to start for next row? Actually x is constant across rows.
    # We advanced r13 in the loop. We must reset it to original x for each row.
    # So we should not modify r13. Use a temporary register for x pointer.
    # Let's fix: use r14? but r14 is y. We have r8, r9, r10, r11, r12, r13, r14, r15.
    # We'll use r8 as temporary x pointer (since r8 is y, but we have y in r14).
    # Actually we saved y in r14. r8 is free (caller-saved). We'll use r8 for x pointer in dot loop.
    # But we need to preserve r8? No, it's caller-saved. We can use it.
    # Let's redo the dot product with a temporary pointer.

    # We'll restructure the whole function with better register allocation.

    # Given the complexity, let's rewrite the entire function with a clear register map.

    # We'll pop the saved registers and start over with a cleaner version.

    # But we are already in the middle of the function. Let's abandon this and write a clean version.

    # We'll output a clean version below.

    # For now, we'll just put a placeholder and then provide the correct code in the final answer.

    # Since we cannot output incomplete code, we'll write the complete correct implementation now.

    # We'll start from the beginning with a proper plan.

    # Register allocation:
    # r10 = m
    # r11 = n
    # r12 = A
    # r13 = x
    # r14 = y
    # r15 = tmp
    # rax = i (row index)
    # rbx = row pointer (A + i*n*8)
    # rcx = loop counter (n/4, etc.)
    # rdx = temporary (for remainder, etc.)
    # r8  = temporary x pointer for dot product
    # r9  = temporary y pointer for update
    # We'll save r12-r15, rbx, rbp.

    # We'll write the code now.

    # But we are in the middle of the function. Let's just write the entire function from scratch in the final answer.

    # The above was a draft. We'll now produce the final correct code.

    # We'll erase the above and write the complete function.

    # However, the instruction says "Answer with the complete .S file in a single 