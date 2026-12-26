        .section .note.GNU-stack,"",@progbits

        .text
        .globl  spmv
        .type   spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V arguments:
#   %rdi = nrows, %rsi = ncols (not needed),
#   %rdx = rowptr, %rcx = col, %r8 = val, %r9 = x,
#   8(%rsp) = y
#
# Register map inside the function
#   %rdi  = walking pointer over rowptr
#   %rcx  = walking pointer over col  (start of the current row)
#   %r8   = walking pointer over val  (start of the current row)
#   %r9   = x
#   %r10  = walking pointer over y
#   %r11  = one past the end of y
#   %rdx  = number of nonzeros left in the current row
#   %rsi,%rax = scratch (column indices)
#   %xmm0 = running sum of the current row
#
# Products are accumulated in strict left-to-right order (same rounding as
# the obvious C loop); the multiplies and the memory accesses of different
# elements are issued in parallel and software prefetch is used for the
# indirect accesses through x.
#
spmv:
        movq    8(%rsp), %r10            # y
        leaq    (%r10,%rdi,8), %r11      # end of y
        movq    (%rdx), %rax             # rowptr[0]
        leaq    (%rcx,%rax,8), %rcx      # &col[rowptr[0]]
        leaq    (%r8,%rax,8), %r8        # &val[rowptr[0]]
        movq    %rdx, %rdi               # rowptr walking pointer

# ------------------------------------------------------------------ rows ---
        .align  16
.Lrow:
        cmpq    %r11, %r10
        jge     .Ldone

        movq    (%rdi), %rax             # j    = rowptr[i]
        addq    $8, %rdi                 # ->   &rowptr[i+1]
        movq    (%rdi), %rdx             # jend = rowptr[i+1]
        subq    %rax, %rdx               # n    = jend - j

        xorpd   %xmm0, %xmm0             # sum = 0.0
        testq   %rdx, %rdx
        jle     .Lstore                  # empty (or degenerate) row

        cmpq    $100, %rdx
        jge     .Lpf                     # long rows: use prefetching loop

# ------------------------------------------------- main loop, 4 per pass ---
.Lmain:
        cmpq    $4, %rdx
        jl      .Ltail

        .align  16
.Lunroll4:
        movq    (%rcx), %rsi             # c0
        movq    8(%rcx), %rax            # c1
        movsd   (%r8), %xmm2             # v0
        movsd   8(%r8), %xmm3            # v1
        movsd   (%r9,%rsi,8), %xmm4      # x[c0]
        movsd   (%r9,%rax,8), %xmm5      # x[c1]
        mulsd   %xmm4, %xmm2             # p0 = v0 * x[c0]
        mulsd   %xmm5, %xmm3             # p1 = v1 * x[c1]
        movq    16(%rcx), %rsi           # c2
        movq    24(%rcx), %rax           # c3
        movsd   16(%r8), %xmm6           # v2
        movsd   24(%r8), %xmm7           # v3
        movsd   (%r9,%rsi,8), %xmm8      # x[c2]
        movsd   (%r9,%rax,8), %xmm9      # x[c3]
        mulsd   %xmm8, %xmm6             # p2
        mulsd   %xmm9, %xmm7             # p3
        addsd   %xmm2, %xmm0             # sum += p0
        addsd   %xmm3, %xmm0             # sum += p1
        addsd   %xmm6, %xmm0             # sum += p2
        addsd   %xmm7, %xmm0             # sum += p3
        addq    $32, %rcx
        addq    $32, %r8
        subq    $4, %rdx
        cmpq    $4, %rdx
        jge     .Lunroll4

# ----------------------------------------------------- remainder elements --
.Ltail:
        cmpq    $2, %rdx
        jl      .Ltail1
        movq    (%rcx), %rsi
        movq    8(%rcx), %rax
        movsd   (%r8), %xmm2
        movsd   8(%r8), %xmm3
        movsd   (%r9,%rsi,8), %xmm4
        movsd   (%r9,%rax,8), %xmm5
        mulsd   %xmm4, %xmm2
        mulsd   %xmm5, %xmm3
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        addq    $16, %rcx
        addq    $16, %r8
        subq    $2, %rdx

.Ltail1:
        testq   %rdx, %rdx
        jle     .Lstore
        movq    (%rcx), %rsi
        movsd   (%r8), %xmm2
        movsd   (%r9,%rsi,8), %xmm4
        mulsd   %xmm4, %xmm2
        addsd   %xmm2, %xmm0
        addq    $8, %rcx
        addq    $8, %r8

# ------------------------------------------------------------- next row ---
.Lstore:
        movsd   %xmm0, (%r10)
        addq    $8, %r10
        jmp     .Lrow

# ------------------------------------------- prefetching loop, 4 per pass --
# entered only while at least 100 nonzeros remain, so the prefetch distance
# of 96 elements (768 bytes) always stays inside the current row.
        .align  16
.Lpf:
        movq    768(%rcx), %rax          # column 96 elements ahead
        prefetcht0 (%r9,%rax,8)          # warm up x[...]
        prefetcht0 768(%r8)              # warm up val
        prefetcht0 768(%rcx)             # warm up col
        movq    (%rcx), %rsi
        movq    8(%rcx), %rax
        movsd   (%r8), %xmm2
        movsd   8(%r8), %xmm3
        movsd   (%r9,%rsi,8), %xmm4
        movsd   (%r9,%rax,8), %xmm5
        mulsd   %xmm4, %xmm2
        mulsd   %xmm5, %xmm3
        movq    16(%rcx), %rsi
        movq    24(%rcx), %rax
        movsd   16(%r8), %xmm6
        movsd   24(%r8), %xmm7
        movsd   (%r9,%rsi,8), %xmm8
        movsd   (%r9,%rax,8), %xmm9
        mulsd   %xmm8, %xmm6
        mulsd   %xmm9, %xmm7
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        addsd   %xmm6, %xmm0
        addsd   %xmm7, %xmm0
        addq    $32, %rcx
        addq    $32, %r8
        subq    $4, %rdx
        cmpq    $100, %rdx
        jge     .Lpf
        jmp     .Lmain

.Ldone:
        ret

        .size   spmv, .-spmv
