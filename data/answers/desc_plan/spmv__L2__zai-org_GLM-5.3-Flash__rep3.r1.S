# spmv -- y = M*x for a CSR-format sparse matrix M
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 entry state:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val,
#   r9 = x, y = first stack argument (40(%rsp) after the 4 pushes)
#
# Only AVX / AVX2 instructions are used (no FMA3, no AVX-512).
# The vector chunk path uses vgatherqpd, whose indices are FULL 64-bit
# qwords, so column indices are used exactly (no 32-bit truncation).
#
# Register usage:
#   r10 = rowptr cursor          r11 = col cursor
#   r12 = val cursor             r13 = x base
#   r14 = rowptr end             rbx = y cursor
#   rax/rdx/rsi/rcx/r8 = scratch
#   ymm0 = values, ymm1 = 64-bit gather indices, ymm2 = gathered x,
#   ymm3 = row accumulator, ymm5 = gather mask (all ones),
#   xmm0/xmm4/xmm6 = reduction / scalar-tail scratch

    .text
    .globl  spmv
    .type   spmv, @function

spmv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14                    # 4 pushes + return address -> y at 40(%rsp)

    mov     40(%rsp), %rbx          # y
    mov     %rdx, %r10              # rowptr cursor
    mov     %rcx, %r11              # col cursor
    mov     %r8,  %r12              # val cursor
    mov     %r9,  %r13              # x base
    lea     (%r10,%rdi,8), %r14     # rowptr + 8*nrows
    vpcmpeqd %ymm5, %ymm5, %ymm5    # full gather mask (all lanes gathered)

.Lrow:
    cmp     %r14, %r10
    jae     .Ldone
    mov     (%r10), %rdx            # rowptr[i]
    mov     8(%r10), %rsi           # rowptr[i+1] (always in bounds: nrows+1 entries)
    sub     %rdx, %rsi              # row length (number of nonzeros)
    lea     (%r11,%rsi,8), %rcx     # end pointer for this row's col/val entries
    vxorps  %ymm3, %ymm3, %ymm3     # zero row accumulator
    vxorps  %xmm6, %xmm6, %xmm6     # zero scalar-tail accumulator

.Lvec:                              # main loop: chunks of 4 nonzeros
    lea     32(%r11), %rax
    cmp     %rcx, %rax
    ja      .Ltail                  # fewer than 4 nonzeros left
    vmovdqu (%r11), %ymm1           # 4 column indices (full 64-bit each)
    vmovups (%r12), %ymm0           # 4 values
    vgatherqpd %ymm5, (%r13,%ymm1,8), %ymm2   # ymm2 = x[i0..i3]
    vmulpd  %ymm0, %ymm2, %ymm2     # ymm2 = val * x
    vaddpd  %ymm2, %ymm3, %ymm3     # ymm3 += ymm2
    add     $32, %r11
    add     $32, %r12
    jmp     .Lvec

.Ltail:                             # scalar tail: 0..3 nonzeros
    cmp     %rcx, %r11
    jae     .Lstorerow
    mov     (%r11), %rax            # column index (full 64 bits, exact)
    vmovsd  (%r12), %xmm0           # value
    vmovsd  (%r13,%rax,8), %xmm1    # x[col]
    vmulsd  %xmm0, %xmm1, %xmm1     # val * x[col]
    vaddsd  %xmm1, %xmm6, %xmm6     # accumulate
    add     $8, %r11
    add     $8, %r12
    jmp     .Ltail

.Lstorerow:
    # horizontal sum of ymm3 = [a0,a1,a2,a3]
    vextractf128 $1, %ymm3, %xmm4   # xmm4 = [a2,a3]
    vaddpd  %xmm3, %xmm4, %xmm4     # xmm4 = [a0+a2, a1+a3]
    vpermilpd $1, %xmm4, %xmm0      # xmm0 = [a1+a3, a0+a2]
    vaddsd  %xmm4, %xmm0, %xmm0     # (a0+a2)+(a1+a3)
    vaddsd  %xmm6, %xmm0, %xmm0     # add scalar-tail part
    vmovsd  %xmm0, (%rbx)           # y[i] (stored for every row, incl. empty)
    add     $8, %rbx
    add     $8, %r10
    cmp     %r14, %r10
    jb      .Lrow

.Ldone:
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   spmv, .-spmv
