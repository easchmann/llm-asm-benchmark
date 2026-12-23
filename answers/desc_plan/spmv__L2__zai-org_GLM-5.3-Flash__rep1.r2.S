# spmv - sparse matrix (CSR) times dense vector
# void spmv(long nrows, long ncols, const long *rowptr,
#           const long *col, const double *val,
#           const double *x, double *y)
# GNU assembler, AT&T syntax, x86-64 SysV.

    .text
    .globl spmv
    .type spmv, @function

spmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14                     # 5 pushes = 40 bytes

    # y is the first stack argument: at entry rsp+8 = y.
    # After 5 pushes: retaddr at 40(%rsp), y at 48(%rsp).
    mov 48(%rsp), %rbp

    # IMPORTANT: cpuid clobbers rax, rbx, rcx AND rdx.  rowptr (rdx) and
    # col (rcx) must therefore be relocated before any cpuid is executed
    # (they held live pointers in the previous version -> SIGSEGV).
    # cpuid does not touch rsi/rdi/r8/r9, so they may carry values across.
    mov %rdx, %rsi                # rowptr (ncols is no longer needed)
    mov %rcx, %r10                # walking pointer into col
    mov %r8,  %r11                # walking pointer into val
    # rdi = nrows, r9 = x, rbp = y : all survive cpuid.

    # ---------------- CPU dispatch: use AVX2 gather if available --------
    xor %eax, %eax
    xor %ecx, %ecx
    cpuid                         # eax = max input leaf
    cmp $7, %eax
    jb .Lscalar                   # no leaf 7 -> no AVX2
    mov $7, %eax
    xor %ecx, %ecx
    cpuid                         # ebx = feature bits of leaf 7
    test $0x04000000, %ebx        # bit 27: OSXSAVE
    je .Lscalar
    test $0x20, %ebx              # bit 5: AVX2
    je .Lscalar
    xor %ecx, %ecx                # XGETBV(0)
    xgetbv                        # edx:eax = XCR0
    and $0x6, %eax                # XMM (bit1) | YMM (bit2) enabled
    cmp $0x6, %eax
    jne .Lscalar

    mov %rsi, %rbx                # walking pointer into rowptr
    jmp .Lavx2

# =====================================================================
# AVX2 path
# =====================================================================
.Lavx2:
    # r10 = col ptr, r11 = val ptr, r9 = x, rdi = rows remaining,
    # rbp = y ptr, rbx = rowptr ptr, r13 = cur index, r12 = row end,
    # r14 = scalar col scratch, ymm3 = gather mask (vgatherqpd zeroes
    # the mask register on completion, so it is rebuilt every block).

.Lavx_row:
    mov (%rbx), %r13              # rowptr[i]   (start index)
    mov 8(%rbx), %r12             # rowptr[i+1] (end index)
    add $8, %rbx
    vxorpd %xmm0, %xmm0, %xmm0    # zero 256-bit accumulator (upper clear too)

    lea -3(%r12), %rcx            # vector loop while r13 <= r12-4
.Lavx_vec:
    cmp %rcx, %r13
    jge .Lavx_tail
    vmovupd (%r10), %ymm4         # col[k..k+3] (4 longs)
    add $32, %r10
    vmovupd (%r11), %ymm2         # val[k..k+3] (4 doubles)
    add $32, %r11
    vpcmpeqd %ymm3, %ymm3, %ymm3  # rebuild gather mask
    vgatherqpd %ymm3, (%r9,%ymm4,8), %ymm1    # x[col[k+j]] for j=0..3
    vmulpd %ymm2, %ymm1, %ymm1    # val * x
    vaddpd %ymm1, %ymm0, %ymm0    # accumulate
    add $4, %r13
    jmp .Lavx_vec

.Lavx_tail:                       # 0..3 remaining elements, scalar
    cmp %r12, %r13
    jge .Lavx_store
    mov (%r10), %r14              # col[k]
    add $8, %r10
    movsd (%r11), %xmm2           # val[k]
    add $8, %r11
    mulsd (%r9,%r14,8), %xmm2     # * x[col[k]]
    addsd %xmm2, %xmm0
    inc %r13
    jmp .Lavx_tail

.Lavx_store:                      # horizontal sum ymm0 -> y[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0    # (x0+x2, x1+x3)
    vhaddpd %xmm0, %xmm0, %xmm0   # lane0 = full sum
    vmovsd %xmm0, (%rbp)
    add $8, %rbp
    dec %rdi
    jnz .Lavx_row
    vzeroupper
    jmp .Lepilogue

# =====================================================================
# Scalar / SSE2 fallback path (identical structure, no ymm state)
# =====================================================================
.Lscalar:
    mov %rsi, %rbx                # walking pointer into rowptr

.Lsc_row:
    mov (%rbx), %r13
    mov 8(%rbx), %r12
    add $8, %rbx
    xorps %xmm0, %xmm0
    cmp %r12, %r13
    jge .Lsc_store
.Lsc_inner:
    mov (%r10), %r14
    add $8, %r10
    movsd (%r11), %xmm2
    add $8, %r11
    mulsd (%r9,%r14,8), %xmm2
    addsd %xmm2, %xmm0
    inc %r13
    cmp %r12, %r13
    jl .Lsc_inner
.Lsc_store:
    movsd %xmm0, (%rbp)
    add $8, %rbp
    dec %rdi
    jnz .Lsc_row

.Lepilogue:
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size spmv, .-spmv
