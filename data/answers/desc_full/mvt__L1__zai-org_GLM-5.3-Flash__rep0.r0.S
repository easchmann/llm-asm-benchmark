# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j]   * y_1[j]      (row-wise accumulation)
# x2[i] += sum_j A[j*n+i]   * y_2[j]      (column-wise accumulation)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses only AVX (128/256-bit), no AVX-512, no FMA.

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Register map:
    #   r15 = n
    #   r14 = x1 cursor (advances one double per row)
    #   r13 = x2 base
    #   r12 = y_1 base
    #   rbx = y_2 cursor (advances one double per row)
    #   r9  = A base
    #   r10 = byte offset of current row of A
    #   r11 = n_vec  = n & ~3   (vector loop trip count in doubles)
    #   rdi = n_vec * 8         (limit for vector loop, byte offset)
    #   rcx = row-loop counter
    #   rsi = vector byte offset, rax = scalar tail index
    mov     %rdi, %r15                  # n
    mov     %rsi, %r14                  # x1
    mov     %rdx, %r13                  # x2
    mov     %rcx, %r12                  # y_1
    mov     %r8,  %rbx                  # y_2
    # %r9 already holds A

    mov     %r15, %r11
    and     $-4,  %r11                  # n_vec = n - (n % 4)
    mov     %r11, %rdi
    shl     $3,   %rdi                  # byte limit for vector loops

# -------------------------------------------------------------------
# Part 1: x1[i] += dot(row i of A, y_1)
# -------------------------------------------------------------------
    xor     %r10, %r10                  # row byte offset = 0
    mov     %r15, %rcx                  # row counter = n
.rowloop1:
    vxorpd  %ymm0, %ymm0, %ymm0         # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3         # scalar accumulator (tail)
    xor     %rsi, %rsi                  # j byte offset
.vec1:
    cmp     %rdi, %rsi
    jae     .vec1_done
    vmovupd (%r9,%r10,1), %ymm2         # A[i][j .. j+3]
    vmovupd (%r12,%rsi,1), %ymm1        # y_1[j .. j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %rsi
    jmp     .vec1
.vec1_done:
    mov     %r11, %rax                  # tail index j = n_vec
.tail1:
    cmp     %r15, %rax
    jae     .tail1_done
    vmovsd  (%r9,%r10,%rax*8? no: use lea form below), %xmm1
    ...)
# (placeholder removed - see actual loop below)
.tail1_done:
    ...)
