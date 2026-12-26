.file   "atax.S"
.text
.globl  atax
.type   atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# RDI = m, RSI = n, RDX = A, RCX = x, R8 = y, R9 = tmp
atax:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Register setup
    # ------------------------------------------------------------
    movq    %rsi, %r12          # R12 = n (columns)
    movq    %r12, %r14
    shlq    $3, %r14            # R14 = row stride in bytes = n * 8
    movq    %rdx, %r13          # R13 = current row pointer (starts at A)
    xorq    %r15, %r15          # R15 = row index i = 0
    movq    %rdi, %rbx          # RBX = m (rows remaining)

    # ------------------------------------------------------------
    # Zero y array (size n)
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0     # YMM0 = zero vector (4 doubles)
    xorq    %r11, %r11              # R11 = element index for vector loop (0,4,8,...)

.Lzero_y_vec:
    cmpq    %r12, %r11
    jge     .Lzero_y_scalar
    vmovupd %ymm0, (%r8, %r11, 8)   # store 4 zeros to y
    addq    $4, %r11
    jmp     .Lzero_y_vec

.Lzero_y_scalar:
    # R11 now holds the first unprocessed element index (multiple of 4)
    movq    %r11, %r10              # R10 = scalar index
.Lzero_y_scalar_loop:
    cmpq    %r12, %r10
    jge     .Louter_loop
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8, %r10, 8)
    incq    %r10
    jmp     .Lzero_y_scalar_loop

# ------------------------------------------------------------
# Outer loop over rows i = 0 .. m-1
# ------------------------------------------------------------
.Louter_loop:
    testq   %rbx, %rbx
    jz      .Ldone

    # --------------------------------------------------------
    # Inner loop 1: tmp[i] = dot(row_i, x)
    # --------------------------------------------------------
    vxorpd  %ymm1, %ymm1, %ymm1     # YMM1 = dot product accumulator (4 doubles)
    xorq    %r11, %r11              # R11 = element index (0,4,8,...)

.Ldot_vec:
    cmpq    %r12, %r11
    jge     .Ldot_hsum
    vmovupd (%r13, %r11, 8), %ymm3      # load 4 elements from A row
    vmovupd (%rcx, %r11, 8), %ymm4      # load 4 elements from x
    vmulpd  %ymm4, %ymm3, %ymm3         # multiply
    vaddpd  %ymm3, %ymm1, %ymm1         # accumulate
    addq    $4, %r11
    jmp     .Ldot_vec

.Ldot_hsum:
    # Horizontal sum of YMM1 -> XMM1
    vextractf128 $1, %ymm1, %xmm2       # high 128 bits
    vaddpd  %xmm2, %xmm1, %xmm1         # add low + high
    vhaddpd %xmm1, %xmm1, %xmm1         # horizontal add within 128-bit
    # now XMM1[0] holds the sum of 4 elements

    # Scalar remainder for n % 4
    movq    %r11, %r10                  # R10 = scalar index
.Ldot_scalar:
    cmpq    %r12, %r10
    jge     .Ldot_store
    vmovsd  (%r13, %r10, 8), %xmm2      # load A[i][j]
    vmovsd  (%rcx, %r10, 8), %xmm3      # load x[j]
    vmulsd  %xmm3, %xmm2, %xmm2         # multiply
    vaddsd  %xmm2, %xmm1, %xmm1         # accumulate
    incq    %r10
    jmp     .Ldot_scalar

.Ldot_store:
    vmovsd  %xmm1, (%r9, %r15, 8)       # tmp[i] = dot product

    # --------------------------------------------------------
    # Inner loop 2: y += row_i * tmp[i]
    # --------------------------------------------------------
    vbroadcastsd (%r9, %r15, 8), %ymm2  # YMM2 = broadcast tmp[i] (4 copies)

    xorq    %r11, %r11                  # R11 = element index (0,4,8,...)

.Lupdate_vec:
    cmpq    %r12, %r11
    jge     .Lupdate_scalar
    vmovupd (%r13, %r11, 8), %ymm3      # load 4 elements from A row
    vmulpd  %ymm2, %ymm3, %ymm3         # multiply by tmp[i]
    vaddpd  (%r8, %r11, 8), %ymm3, %ymm3 # add y[j..j+3]
    vmovupd %ymm3, (%r8, %r11, 8)       # store back to y
    addq    $4, %r11
    jmp     .Lupdate_vec

.Lupdate_scalar:
    movq    %r11, %r10                  # R10 = scalar index
.Lupdate_scalar_loop:
    cmpq    %r12, %r10
    jge     .Lnext_row
    vmovsd  (%r13, %r10, 8), %xmm3      # load A[i][j]
    vmulsd  %xmm2, %xmm3, %xmm3         # multiply by tmp[i] (low 64 bits of YMM2)
    vaddsd  (%r8, %r10, 8), %xmm3, %xmm3 # add y[j]
    vmovsd  %xmm3, (%r8, %r10, 8)       # store back
    incq    %r10
    jmp     .Lupdate_scalar_loop

.Lnext_row:
    addq    %r14, %r13                  # advance row pointer by row stride
    incq    %r15                        # i++
    decq    %rbx                        # rows remaining--
    jmp     .Louter_loop

.Ldone:
    # ------------------------------------------------------------
    # Epilogue: restore callee-saved registers and return
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size   atax, .-atax
