# atax.S - Matrix transpose-vector multiplication (ATAx)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V AMD64 ABI, GNU assembler, AT&T syntax
# Uses AVX2 (YMM registers) for double precision (4 doubles per vector)

.section .text
.globl atax
.type atax, @function

atax:
    # ------------------------------------------------------------
    # Register assignment (caller-saved):
    #   RDI = m (outer loop counter)
    #   RSI = n (constant)
    #   RDX = A base (constant)
    #   RCX = x base (constant)
    #   R8  = y base (constant)
    #   R9  = tmp pointer (advances each outer iteration)
    #   R10 = n*8 (byte stride of a row) / temporary y pointer during zeroing
    #   R11 = current row pointer (advances through A)
    #   RAX = inner loop counter
    #   RDX reused as x_ptr / y_ptr inside loops
    #   YMM0 = dot product accumulator
    #   YMM1, YMM2 = temporaries for loads
    #   YMM3 = broadcasted tmp[i]
    # ------------------------------------------------------------

    # ---------- Zero y array (length n) ----------
    vxorpd  %ymm0, %ymm0, %ymm0          # ymm0 = 0
    movq    %rsi, %rax                   # rax = n
    movq    %r8, %r10                    # r10 = y pointer (temporary)
    shrq    $2, %rax                     # vector count = n/4
    je      .zero_remainder
.zero_vec_loop:
    vmovupd %ymm0, (%r10)                # store 4 zeros
    addq    $32, %r10
    decq    %rax
    jne     .zero_vec_loop
.zero_remainder:
    movq    %rsi, %rax
    andq    $3, %rax                     # remainder = n%4
    je      .zero_done
.zero_scalar_loop:
    vmovsd  %xmm0, (%r10)                # store one zero
    addq    $8, %r10
    decq    %rax
    jne     .zero_scalar_loop
.zero_done:

    # ---------- Precompute constants ----------
    leaq    (,%rsi,8), %r10              # r10 = n*8 (row stride in bytes)
    movq    %rdx, %r11                   # r11 = current row pointer (starts at A)

    # ---------- Outer loop over i = 0..m-1 ----------
    testq   %rdi, %rdi
    je      .end
.outer_loop:
    # ---- Dot product: tmp[i] = sum_j A[i*n+j] * x[j] ----
    vxorpd  %ymm0, %ymm0, %ymm0          # clear accumulator
    movq    %rcx, %rdx                   # rdx = x pointer (starts at x base)
    movq    %rsi, %rax
    shrq    $2, %rax                     # vector count
    je      .dot_remainder
.dot_vec_loop:
    vmovupd (%r11), %ymm1                # load 4 elements of A row
    vmovupd (%rdx), %ymm2                # load 4 elements of x
    vmulpd  %ymm2, %ymm1, %ymm1          # ymm1 = A * x
    vaddpd  %ymm1, %ymm0, %ymm0          # accumulate
    addq    $32, %r11
    addq    $32, %rdx
    decq    %rax
    jne     .dot_vec_loop
.dot_remainder:
    movq    %rsi, %rax
    andq    $3, %rax                     # remainder
    je      .dot_done
.dot_scalar_loop:
    vmovsd  (%r11), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0          # scalar accumulate (low 64 bits of ymm0)
    addq    $8, %r11
    addq    $8, %rdx
    decq    %rax
    jne     .dot_scalar_loop
.dot_done:
    # Horizontal sum of ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = upper 128 bits (lanes 2,3)
    vaddpd  %xmm1, %xmm0, %xmm0          # xmm0 = [lane0+lane2, lane1+lane3]
    vhaddpd %xmm0, %xmm0, %xmm0          # xmm0 = [sum, sum] where sum = lane0+lane1+lane2+lane3

    # Broadcast tmp[i] to all lanes of ymm3 directly from xmm0 (avoid store-forwarding)
    vbroadcastsd %xmm0, %ymm3

    # Store tmp[i]
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9                      # advance tmp pointer

    # ---- Update y: y[j] += A[i*n+j] * tmp[i] ----
    subq    %r10, %r11                   # rewind row pointer to start of row
    movq    %r8, %rdx                    # rdx = y pointer (starts at y base)
    movq    %rsi, %rax
    shrq    $2, %rax                     # vector count
    je      .update_remainder
.update_vec_loop:
    vmovupd (%r11), %ymm1                # load 4 elements of A row
    vmovupd (%rdx), %ymm2                # load 4 elements of y
    vmulpd  %ymm3, %ymm1, %ymm1          # ymm1 = A * tmp[i]
    vaddpd  %ymm1, %ymm2, %ymm2          # ymm2 = y + A*tmp[i]
    vmovupd %ymm2, (%rdx)                # store back to y
    addq    $32, %r11
    addq    $32, %rdx
    decq    %rax
    jne     .update_vec_loop
.update_remainder:
    movq    %rsi, %rax
    andq    $3, %rax                     # remainder
    je      .update_done
.update_scalar_loop:
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1          # xmm3 holds broadcasted tmp[i] in low 64 bits
    vmovsd  (%rdx), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %r11
    addq    $8, %rdx
    decq    %rax
    jne     .update_scalar_loop
.update_done:
    # After update loop, r11 points to start of next row (advanced by n*8 total)
    decq    %rdi                         # decrement m
    jne     .outer_loop

.end:
    vzeroupper                           # good practice before returning to possible SSE code
    ret

.size atax, .-atax
