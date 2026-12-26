# spmv.S — CSR sparse matrix times dense vector (y = A * x)
# GNU assembler, AT&T syntax, x86-64 Linux (System V ABI).
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Arguments at entry:
#   rdi = nrows        rsi = ncols (unused) rdx = rowptr
#   rcx = col          r8  = val            r9  = x
#   8(%rsp) = y  (after 3 pushes: 32(%rsp))
#
# Uses AVX2 (vgatherdpd, vinserti128) for the vector body and
# SSE2-class scalar throughput for the tail / scalar-only rows.

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    push   %r12                     # callee-saved: r12 = walking col ptr
    push   %r13                     # r13 = walking val ptr
    push   %r14                     # r14 = walking rowptr ptr
    mov    32(%rsp), %r10           # y (out pointer), walks by 8 per row

    # all-ones dword mask for vgatherdpd (bit 63 of each qword selects)
    vpcmpeqd %ymm3, %ymm3, %ymm3

    mov    %rcx, %r12               # col  walking pointer
    mov    %r8,  %r13               # val  walking pointer
    mov    %rdx, %r14               # rowptr walking pointer

.Lrow_loop:
    # --- fetch this row's nonzero range from rowptr ---
    mov    (%r14), %rsi             # start = rowptr[i]
    mov    8(%r14), %r11            # end   = rowptr[i+1]
    add    $8, %r14                 # next rowptr entry
    sub    %rsi, %r11               # r11 = count = end - start (>= 0)

    vxorpd %ymm0, %ymm0, %ymm0      # ymm0 = vector accumulator (4 lanes)
    vxorpd %xmm5, %xmm5, %xmm5      # xmm5 = scalar accumulator (tail)

    # --- vector body: 4 nonzeros per iteration (count >= 4) ---
.Lvec_loop:
    cmp    $4, %r11
    jl     .Ltail
    # build dword index vector {col[k], col[k+1], col[k+2], col[k+3]}
    vmovdqu  (%r12), %xmm2          # longs k, k+1
    vpshufd  $0x08, %xmm2, %xmm2   # keep low dword of each long
    vmovdqu 16(%r12), %xmm6        # longs k+2, k+3
    vpshufd  $0x08, %xmm6, %xmm6
    vinserti128 $1, %xmm6, %ymm2, %ymm2
    # gather x[col[k..k+3]]  (scale 8: dword index -> double element)
    vgatherdpd %ymm3, (%r9,%ymm2,8), %ymm1
    vmovupd (%r13), %ymm4           # val[k..k+3]
    vmulpd  %ymm4, %ymm1, %ymm1    # val * x
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    add    $32, %r12
    add    $32, %r13
    sub    $4, %r11
    jmp    .Lvec_loop

    # --- scalar tail: 0..3 remaining nonzeros ---
.Ltail:
    test   %r11, %r11
    jz     .Lrow_done
    mov    (%r12), %rax             # col[k] (full 64-bit index)
    vmovsd (%r13), %xmm1            # val[k]
    vmulsd (%r9,%rax,8), %xmm1, %xmm1   # val[k] * x[col[k]]
    vaddsd %xmm1, %xmm5, %xmm5      # accumulate
    add    $8, %r12
    add    $8, %r13
    dec    %r11
    jnz    .Ltail

.Lrow_done:
    # --- reduce ymm0 into xmm5, add into scalar accumulator ---
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # [a0+a2, a1+a3]
    vunpckhpd %xmm0, %xmm0, %xmm1   # broadcast high
    vaddsd %xmm1, %xmm0, %xmm0      # full sum of 4 lanes
    vaddsd %xmm0, %xmm5, %xmm5      # += tail products
    vmovsd %xmm5, (%r10)            # y[i] (0.0 for empty rows)
    add    $8, %r10

    dec    %rdi
    jnz    .Lrow_loop

    vzeroupper
    pop    %r14
    pop    %r13
    pop    %r12
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
