# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# Phase 1: tmp[i] = sum_j A[i][j]*x[j]      (row dot products)
# Phase 2: y[j]   = sum_i A[i][j]*tmp[i]    (chunked outer-product accumulation)
#
# System V ABI: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
#
# Uses plain AVX1 only (no FMA/AVX2/AVX-512 required):
#   - vbroadcastsd memory form (AVX1) broadcasts tmp[i]; the register
#     form would be AVX2-only, so it is deliberately avoided.
    .text
    .p2align 4
    .globl atax
    .type atax, @function
atax:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx          # rbx = m
    mov %rsi, %rbp          # rbp = n
    mov %rdx, %r13          # r13 = A
    mov %rcx, %r14          # r14 = x
    mov %r8,  %r15          # r15 = y
    mov %rsi, %r12
    shl $3, %r12            # r12 = n*8 (row stride in bytes)

# ---------------- Phase 1: tmp[i] = dot(row_i, x) ----------------
# r9 = tmp base (never clobbered), r10 = current tmp[i] slot
    mov %r9,  %r10
    mov %r13, %rax          # rax = current row of A
    mov %rbx, %rdx          # rdx = m row counter
.Lrow:
    vpxor %ymm0, %ymm0, %ymm0       # accumulator lanes 0-3
    vpxor %ymm1, %ymm1, %ymm1       # accumulator lanes 4-7
    mov %r14, %rsi          # rsi = x pointer (x + j*8)
    mov %rax, %rdi          # rdi = A row pointer (A + i*n*8 + j*8)
    mov %rbp, %r11
    and $-4, %r11           # r11 = full = n & ~3
    jz .Lred1
    mov %r11, %rcx
    shr $3, %rcx            # number of 8-double groups
    jz .Lone4
.Leight:
    vmovupd (%rsi), %ymm2           # x[j..j+3], unaligned
    vmovupd (%rdi), %ymm3           # A[i][j..j+3], unaligned
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rsi), %ymm2         # x[j+4..j+7]
    vmovupd 32(%rdi), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add $64, %rsi
    add $64, %rdi
    dec %rcx
    jnz .Leight
    vaddpd  %ymm1, %ymm0, %ymm0     # merge accumulators
.Lone4:
    mov %r11, %rcx
    and $4, %rcx            # one leftover 4-double group?
    jz .Lred1
    vmovupd (%rsi), %ymm2
    vmovupd (%rdi), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add $32, %rsi
    add $32, %rdi
.Lred1:
    mov %rbp, %r11
    and $3, %r11            # r11 = n & 3 (scalar tail count)
    jz .Lstore1
.Lt1loop:
    vmovsd (%rsi), %xmm1            # x[j]
    vmulsd (%rdi), %xmm1, %xmm1     # * A[i][j]
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdi
    dec %r11
    jnz .Lt1loop
.Lstore1:
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = lanes 2,3
    vaddpd   %xmm1, %xmm0, %xmm0    # lane0 = a0+a2, lane1 = a1+a3
    vhaddpd  %xmm0, %xmm0, %xmm0    # lane0 = full sum (operands identical => hi+lo)
    vmovsd   %xmm0, (%r10)          # tmp[i]
    add $8, %r10
    add %r12, %rax                  # next row
    dec %rdx
    jnz .Lrow

# ---------------- Phase 2: y[j] = dot(column j, tmp) ----------------
    mov %r15, %r8           # r8  = current y chunk pointer (y base)
    mov %rbp, %rdx
    shr $2, %rdx            # rdx = floor(n/4) chunks
    jz .Ltail2
    mov %r13, %rax          # rax = A pointer at current chunk's columns
.Lchunk:
    vpxor %ymm3, %ymm3, %ymm3       # zero chunk accumulator
    mov %rax, %rsi          # rsi = A row pointer for this column chunk
    mov %r9,  %r10          # r10 = tmp base (reset each chunk)
    mov %rbx, %rcx          # rcx = m row counter
.Lcrow:
    vbroadcastsd (%r10), %ymm1      # AVX1 memory broadcast of tmp[i]
    vmovupd (%rsi), %ymm2           # A[i][j..j+3], unaligned
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    add %r12, %rsi                  # next row
    add $8, %r10                    # next tmp element
    dec %rcx
    jnz .Lcrow
    vmovupd %ymm3, (%r8)            # y[j..j+3], written exactly once
    add $32, %r8
    add $32, %rax
    dec %rdx
    jnz .Lchunk

.Ltail2:
    # scalar columns j = full .. n-1 where full = n & ~3
    mov %rbp, %rcx
    and $3, %rcx            # rcx = number of tail columns
    jz .Ldone
    mov %r13, %rax
    mov %rbp, %rsi
    and $-4, %rsi           # full = n & ~3
    shl $3, %rsi
    add %rsi, %rax          # rax = A + full*8 (first tail column at row 0)
.Lt2outer:
    vpxor %xmm0, %xmm0, %xmm0
    mov %rax, %rsi          # A + i*n*8 + j*8
    mov %r9,  %r10          # tmp base (tmp[0] corresponds to row 0)
    mov %rbx, %rdi          # m counter
.Lt2inner:
    vmovsd (%r10), %xmm1            # tmp[i]
    vmulsd (%rsi), %xmm1, %xmm1     # * A[i][j]
    vaddsd %xmm1, %xmm0, %xmm0
    add %r12, %rsi
    add $8, %r10
    dec %rdi
    jnz .Lt2inner
    vmovsd %xmm0, (%r8)     # y[j]
    add $8, %r8
    add $8, %rax            # next tail column
    dec %rcx
    jnz .Lt2outer

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
.Lend_atax:
    .size atax, .Lend_atax-atax

    .section .note.GNU-stack,"",@progbits
