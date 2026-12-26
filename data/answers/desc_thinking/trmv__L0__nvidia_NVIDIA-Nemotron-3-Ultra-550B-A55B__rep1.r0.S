.section .text
.globl trmv
.type trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# L is n x n row-major lower triangular (including diagonal).
# Computes y = L * x.
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi          # n == 0? (spec says n>=1, but handle gracefully)
    jz      .Ldone

    leaq    (,%rdi,8), %r9      # r9 = stride = n * 8 (bytes per row)
    movq    %rsi, %r8           # r8 = row_ptr = L
    xorq    %r10, %r10          # r10 = i = 0

.Louter_loop:
    cmpq    %rdi, %r10          # if i >= n, done
    jge     .Ldone

    cmpq    $3, %r10            # if i < 3, use scalar-only path
    jl      .Lscalar_only

    # --- Vectorized path (i >= 3) ---
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar accumulator = 0

    movq    %r10, %r11
    subq    $3, %r11                # r11 = i - 3 (last index for full vector)
    xorq    %rax, %rax              # rax = j = 0

.Lvector_loop:
    vmovupd (%r8,%rax,8), %ymm1     # load 4 doubles from L[i][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm2    # load 4 doubles from x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1     # ymm1 = L * x
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %rax                # j += 4
    cmpq    %r11, %rax
    jle     .Lvector_loop

    # Reduce ymm0 (4 elements) to scalar and add to xmm3
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # add low + high -> 2 elements
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add -> sum in xmm0[0]
    vaddsd  %xmm0, %xmm3, %xmm3     # add to scalar sum

    # Scalar tail for remaining elements (j = rax .. i)
.Lscalar_tail:
    cmpq    %r10, %rax
    jg      .Lstore_result
    vmovsd  (%r8,%rax,8), %xmm4
    vmovsd  (%rdx,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rax
    jmp     .Lscalar_tail

.Lstore_result:
    vmovsd  %xmm3, (%rcx,%r10,8)    # y[i] = sum
    addq    %r9, %r8                # row_ptr += stride
    incq    %r10                    # i++
    jmp     .Louter_loop

# --- Scalar-only path (i = 0,1,2) ---
.Lscalar_only:
    vxorpd  %xmm3, %xmm3, %xmm3
    xorq    %rax, %rax
.Lscalar_loop:
    cmpq    %r10, %rax
    jg      .Lstore_result
    vmovsd  (%r8,%rax,8), %xmm4
    vmovsd  (%rdx,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    ret

.size trmv, .-trmv
