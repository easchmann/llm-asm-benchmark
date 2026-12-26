# syrk - single-precision... (double precision) rank-m update of the lower triangle:
#     for 0 <= j <= i < n:  C[i][j] = alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k] + beta*C[i][j]
# Strictly upper triangle of C is left untouched.
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# SysV: rdi=n  rsi=m  xmm0=alpha  xmm1=beta  rdx=C  rcx=A
#
# Strategy: per row i of C, walk columns in blocks of 4 (vectorized along k with
# 4 independent ymm accumulators, one per column).  The trailing partial block
# (r = (i+1) mod 4 columns) uses only the first r accumulators/column-rows, so
# no A row beyond row i is ever read and no C element above the diagonal is
# written.  m mod 4 is handled with per-element vbroadcastsd steps.

    .text
    .globl  syrk
    .type   syrk, @function

# Reduce one ymm accumulator (4 doubles) to a scalar s, then
#   C = alpha*s + beta*C   (scalar RMW at r9 + off)
.macro REDUCE_STORE acc, off
    vextractf128 $0, \acc, %xmm10        # low  pair (A0, A1)
    vextractf128 $1, \acc, %xmm9         # high pair (A2, A3)
    vaddpd       %xmm9, %xmm10, %xmm10   # (A0+A2, A1+A3)
    vhaddpd      %xmm10, %xmm10, %xmm10  # lane0 = full sum
    vmulsd       %xmm0, %xmm10, %xmm10   # s *= alpha
    vmovsd       \off(%r9), %xmm11       # load old C
    vfmadd231sd  %xmm11, %xmm1, %xmm10   # s += beta*C
    vmovsd       %xmm10, \off(%r9)       # store back
.endm

syrk:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx                      # rbx = n (row countdown)
    mov  %rsi, %rbp                      # rbp = m
    mov  %rdx, %r12                      # r12 = C base   (temporary)
    mov  %rcx, %r13                      # r13 = A base
    mov  %r12, %r8                       # r8  = C row i base (starts at row 0)
    mov  %r13, %r11                      # r11 = A row i base (starts at row 0)
    mov  %rbp, %r14
    shl  $3, %r14                        # r14 = 8*m  (A row stride)
    mov  %rbx, %r15
    shl  $3, %r15                        # r15 = 8*n  (C row stride)
    mov  $1, %r10                        # r10 = i+1 = number of columns of row i

.LrowLoop:
    mov  %r8, %r9                        # r9 = C store pointer (column j = 0)
    mov  %r13, %rdx                      # rdx = A + (j+0)*8m  (column-row j+0)
    mov  %r10, %r12
    and  $-4, %r12
    shl  $3, %r12
    add  %r12, %r12, %r12                # (dummy removed below)
    mov  %r10, %r12
    and  $-4, %r12
    lea  (%r8,%r12,8), %r12              # r12 = r8 + 8*(4*floor((i+1)/4)) = full-block store end
.LfblkLoop:
    cmp  %r12, %r9                       # full-block stores done?
    jae  .LtailBlk

# ---- full 4-column block: columns j..j+3, rows of A: j..j+3 (all <= i) ----
    lea  (%rdx,%r14), %rax               # rax = A row j+1
    lea  (%rdx,%r14,2), %rdi             # rdi = A row j+2
    lea  (%rdi,%r14), %rcx               # col = A row j+3 (temp)
    push %r9                             # save C store pointer
    push %rcx                            # A row j+3 lives on the stack
    vxorpd %ymm4, %ymm4, %ymm4           # accumulators for columns j..j+3
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7
    xor  %rsi, %rsi                      # rsi = byte offset of k within a row
    mov  %rbp, %rcx
    shr  $2, %rcx                        # k steps of 4 doubles: floor(m/4)
    jz   .LkT4
.Lk4:
    vmovupd     (%r11,%rsi), %ymm2       # A[i][k..k+3]
    vfmadd231pd (%rdx,%rsi), %ymm2, %ymm4
    vfmadd231pd (%rax,%rsi), %ymm2, %ymm5
    vfmadd231pd (%rdi,%rsi), %ymm2, %ymm6
    vfmadd231pd (%rsp,%rsi), %ymm2, %ymm7
    add  $32, %rsi
    dec  %rcx
    jnz  .Lk4
.LkT4:
    mov  %rbp, %rcx
    and  $3, %rcx                        # m mod 4 scalar steps
    jz   .LEpi4
.Lt4:
    vbroadcastsd (%r11,%rsi), %ymm3       # A[i][k]
    vbroadcastsd (%rdx,%rsi), %ymm8
    vfmadd231pd %ymm8, %ymm3, %ymm4
    vbroadcastsd (%rax,%rsi), %ymm8
    vfmadd231pd %ymm8, %ymm3, %ymm5
    vbroadcastsd (%rdi,%rsi), %ymm8
    vfmadd231pd %ymm8, %ymm3, %ymm6
    vbroadcastsd (%rsp,%rsi), %ymm8
    vfmadd231pd %ymm8, %ymm3, %ymm7
    add  $8, %rsi
    dec  %rcx
    jnz  .Lt4
.LEpi4:
    pop  %rcx                             # discard A row j+3
    pop  %r9                              # restore C store pointer
    REDUCE_STORE %ymm4, 0
    REDUCE_STORE %ymm5, 8
    REDUCE_STORE %ymm6, 16
    REDUCE_STORE %ymm7, 24
    add  $32, %r9                         # next block of columns in C
    lea  (%rdx,%r14,4), %rdx              # column-row pointer j += 4
    jmp  .LfblkLoop

# ---- trailing partial block: r in {1,2,3} = (i+1) mod 4 columns ----
.LtailBlk:
    mov  %r10, %rax
    and  $3, %rax
    jz   .LrowEnd                         # no tail columns
    xor  %rsi, %rsi
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7
    cmp  $2, %rax
    jb   .Lt1
    je   .Lt2

    # r == 3: columns j..j+2 (A rows j..j+2 <= i)
    lea  (%rdx,%r14,2), %rdi
    lea  (%rdx,%r14), %rax
    mov  %rbp, %rcx
    and  $3, %rcx
    jz   .LEpi3
.Lt3loop:
    vbroadcastsd (%r11,%rsi), %ymm3
    vbroadcastsd (%rdx,%rsi), %ymm8
    vfmadd231pd %ymm8, %ymm3, %ymm4
    vbroadcastsd (%rax,%rsi), %ymm8
    vfmadd231pd %ymm8, %ymm3, %ymm5
    vbroadcastsd (%rdi,%rsi), %ymm8
    vfmadd231pd %ymm8, %ymm3, %ymm6
    add  $8, %rsi
    dec  %rcx
    jnz  .Lt3loop
.LEpi3:
    REDUCE_STORE %ymm4, 0
    REDUCE_STORE %ymm5, 8
    REDUCE_STORE %ymm6, 16
    add  $24, %r9
    jmp  .LrowEnd

    # r == 2: columns j..j+1 (A rows j..j+1 <= i)
.Lt2:
    lea  (%rdx,%r14), %rax
    mov  %rbp, %rcx
    and  $3, %rcx
    jz   .LEpi2
.Lt2loop:
    vbroadcastsd (%r11,%rsi), %ymm3
    vbroadcastsd (%rdx,%rsi), %ymm8
    vfmadd231pd %ymm8, %ymm3, %ymm4
    vbroadcastsd (%rax,%rsi), %ymm8
    vfmadd231pd %ymm8, %ymm3, %ymm5
    add  $8, %rsi
    dec  %rcx
    jnz  .Lt2loop
.LEpi2:
    REDUCE_STORE %ymm4, 0
    REDUCE_STORE %ymm5, 8
    add  $16, %r9
    jmp  .LrowEnd

    # r == 1: column j only (A row j == i)
.Lt1:
    mov  %rbp, %rcx
    and  $3, %rcx
    jz   .LEpi1
.Lt1loop:
    vbroadcastsd (%r11,%rsi), %ymm3
    vbroadcastsd (%rdx,%rsi), %ymm8
    vfmadd231pd %ymm8, %ymm3, %ymm4
    add  $8, %rsi
    dec  %rcx
    jnz  .Lt1loop
.LEpi1:
    REDUCE_STORE %ymm4, 0
    add  $8, %r9
    # fall through

.LrowEnd:
    add  %r15, %r8                        # next C row
    add  %r14, %r11                       # next A row
    inc  %r10                             # columns of next row = i+2
    dec  %rbx
    jnz  .LrowLoop

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size syrk, .-syrk
