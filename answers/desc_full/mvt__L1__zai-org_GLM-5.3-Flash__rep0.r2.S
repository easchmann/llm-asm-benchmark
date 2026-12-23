# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j] * y_1[j]   (row-wise accumulation)
# x2[i] += sum_j A[j*n+i] * y_2[j]   (column-wise accumulation)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses only AVX (128/256-bit), no AVX-512, no calls.
#
# Args (SysV): rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Register map:
    #   r15 = n
    #   r14 = x1 cursor (one double per row, part 1)
    #   r13 = x2 base
    #   r12 = y_1 base
    #   rbx = y_2 base
    #   rbp = pointer to current row of A
    #   r9  = A base
    #   r11 = n * 8 (byte stride between rows of A)
    #   rdi = vector byte limit = (n & ~3) * 8
    #   rcx = loop counters, rsi/rax/rdx/r10 temporaries
    mov     %rdi, %r15                  # n
    mov     %rsi, %r14                  # x1
    mov     %rdx, %r13                  # x2
    mov     %rcx, %r12                  # y_1
    mov     %r8,  %rbx                  # y_2
    # %r9 already holds A

    mov     %r15, %r11
    shl     $3,   %r11                  # row stride in bytes = n*8
    mov     %r15, %rdi
    and     $-4,  %rdi                  # n_vec = n & ~3
    shl     $3,   %rdi                  # byte limit for vector loops = n_vec*8

# -------------------------------------------------------------------
# Part 1: x1[i] += dot(row i of A, y_1)
# -------------------------------------------------------------------
    xor     %r10d, %r10d                # row byte offset = 0
    mov     %r15, %rcx                  # row counter
.Lrow1:
    lea     (%r9,%r10,1), %rbp          # rbp = A + i*n (row start, doubles)
    vxorpd  %ymm0, %ymm0, %ymm0         # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3         # scalar accumulator (tail)
    xor     %esi, %esi                  # j byte offset
.Lvec1:
    cmp     %rdi, %rsi
    jae     .Lvec1_done
    vmovupd (%rbp,%rsi,1), %ymm2        # A[i][j .. j+3]
    vmovupd (%r12,%rsi,1), %ymm1        # y_1[j .. j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %rsi
    jmp     .Lvec1
.Lvec1_done:
    mov     %rdi, %rax
    shr     $3,   %rax                  # tail index j = n_vec
.Ltail1:
    cmp     %r15, %rax
    jae     .Ltail1_done
    vmovsd  (%rbp,%rax,8), %xmm1        # A[i][j]
    vmulsd  (%r12,%rax,8), %xmm1, %xmm1 # * y_1[j]
    vaddsd  %xmm1, %xmm3, %xmm3
    inc     %rax
    jmp     .Ltail1
.Ltail1_done:
    # horizontal reduce: xmm0 holds 4 partial sums
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0         # [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0         # low lane = total sum
    vaddsd  %xmm0, %xmm3, %xmm3         # add scalar tail
    vaddsd  (%r14), %xmm3, %xmm3        # += x1[i] (accumulate into existing value)
    vmovsd  %xmm3, (%r14)
    add     $8, %r14
    add     %r11, %r10                  # advance to next row
    dec     %rcx
    jne     .Lrow1

# -------------------------------------------------------------------
# Part 2: x2[i] += sum_j A[j][i] * y_2[j]
# Process 4 columns at a time; inner loop walks rows of A.
# -------------------------------------------------------------------
    mov     %r13, %rsi                  # rsi = x2 cursor (advances 4 doubles)
    mov     %r15, %rcx
    shr     $2,   %rcx                  # number of full 4-column blocks
    xor     %r10d, %r10d                # column offset in doubles
.Lcol:
    test    %rcx, %rcx
    jz      .Ltailcol
    vxorpd  %ymm0, %ymm0, %ymm0         # 4 accumulators (columns i..i+3)
    mov     %r9,  %rbp                  # rbp = &A[0][0]
    xor     %eax, %eax                  # row index j
.Lrow2:
    vbroadcastsd (%rbx,%rax,8), %ymm1   # y_2[j]
    vmovupd (%rbp,%r10,8), %ymm2        # A[j][i .. i+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     %r11, %rbp                  # next row
    inc     %rax
    cmp     %r15, %rax
    jb      .Lrow2
    vaddpd  (%rsi), %ymm0, %ymm0        # += x2[i..i+3] (accumulate into existing)
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    add     $4, %r10
    dec     %rcx
    jne     .Lcol

.Ltailcol:
    # scalar columns: i = n_vec .. n-1
    mov     %r15, %rdx
    and     $-4,  %rdx                  # i = n_vec
.Ltail_col_loop:
    cmp     %r15, %rdx
    jae     .Ldone
    vxorpd  %xmm3, %xmm3, %xmm3         # accumulator for column i
    mov     %r9,  %rbp                  # rbp = &A[0][0]
    xor     %eax, %eax                  # row index j
.Ltail_row_loop:
    vmovsd  (%rbx,%rax,8), %xmm1        # y_2[j]
    vmulsd  (%rbp,%rdx,8), %xmm1, %xmm1 # A[j][i]
    vaddsd  %xmm1, %xmm3, %xmm3
    add     %r11, %rbp
    inc     %rax
    cmp     %r15, %rax
    jb      .Ltail_row_loop
    vaddsd  (%r13,%rdx,8), %xmm3, %xmm3 # += x2[i]
    vmovsd  %xmm3, (%r13,%rdx,8)
    inc     %rdx
    jmp     .Ltail_col_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mvt, .-mvt
