# spmv - sparse matrix-vector multiply (CSR), y = A*x
# GNU assembler, AT&T syntax, x86-64 System V Linux.
# Uses AVX2 (vgatherdpd). No AVX-512. No external calls.

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V entry state:
#   rdi = nrows
#   rsi = ncols            (unused by the algorithm; freely clobbered)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y  is the 7th argument -> first (and only) stack argument; at function
#   entry the return address occupies (%rsp), so y is at 8(%rsp).

    .text
    .globl spmv
    .type   spmv,@function
spmv:
    # Load y (7th argument) before pushing anything: at entry it sits at 8(%rsp).
    mov     8(%rsp), %rsi           # rsi = y base pointer

    push    %rbx                    # callee-saved; keeps stack alignment (one push)
    xor     %ebx, %ebx              # rbx = row index i = 0

.Louter:                            # for i = 0 .. nrows-1
    movq    (%rdx,%rbx,8), %rax     # rax = rowptr[i]     (start index of row i)
    movq    8(%rdx,%rbx,8), %r10    # r10 = rowptr[i+1]   (one-past end index)
    xorps   %xmm6, %xmm6            # xmm6 = 0.0 : row accumulator (empty rows -> 0)
    lea     -4(%r10), %r11          # r11 = end - 4 : vector-loop bound

    # Enter the vector loop only while rax <= r10-4, i.e. a full 4-element
    # chunk fits. Strictly greater -> scalar tail only.
    cmp     %r11, %rax
    jg      .Ltail

.Lvec:                              # process 4 nonzeros per iteration
    vmovupd (%r8,%rax,8), %ymm1     # val[k .. k+3]        (4 doubles, unaligned ok)
    vmovdqu (%rcx,%rax,8), %ymm2    # col[k .. k+3]        (4 int64 indices)

    # Pack the four 64-bit column indices into 32-bit indices in xmm3.
    # Valid indices are >= 0 and < 2^31, so the high dwords are zero and the
    # truncation is lossless.
    vpshufd $0x88, %ymm2, %ymm3     # per lane: pick dwords 0 and 2 (low dwords)
    vpermq  $0xd8, %ymm3, %ymm3     # bring the four low dwords together: xmm3 = [c0,c1,c2,c3]

    # Gather mask must be all ones each iteration: vgatherdpd zeroes mask bits.
    vpcmpeqd %ymm5, %ymm5, %ymm5    # ymm5 = all ones mask
    vgatherdpd %ymm5, (%r9,%xmm3,8), %ymm4   # ymm4 = x[col[k] .. col[k+3]]

    vmulpd  %ymm1, %ymm4, %ymm4     # products
    vextractf128 $1, %ymm4, %xmm1   # high lane products
    vaddpd  %xmm4, %xmm6, %xmm6     # accumulate low lane
    vaddpd  %xmm1, %xmm6, %xmm6     # accumulate high lane (xmm6 = [loPartial, hiPartial])

    add     $4, %rax
    cmp     %r11, %rax
    jle     .Lvec

.Ltail:                             # scalar remainder, 0..3 elements
    cmp     %r10, %rax
    jge     .Lreduce
    vmovsd  (%r8,%rax,8), %xmm1     # val[k]
    movq    (%rcx,%rax,8), %r11     # col[k]
    vmovsd  (%r9,%r11,8), %xmm2     # x[col[k]]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6     # add into lane 0 (which already holds the
                                    #   low-lane vector partials)
    add     $1, %rax
    jmp     .Ltail

.Lreduce:
    # Horizontal sum. State at this point:
    #   xmm6 lane 0 (bits 63:0)   = low-lane vector partials + all scalar terms
    #   xmm6 lane 1 (bits 127:64) = high-lane vector partials
    # Save the full pair, then add lane 1 into lane 0 without destroying it.
    movapd  %xmm6, %xmm7            # xmm7 = [loPart+scal, hiPart]
    unpckhpd %xmm6, %xmm6           # xmm6 = [hiPart, hiPart]
    addsd   %xmm7, %xmm6            # xmm6[0] = hiPart + (loPart+scal) = total

    vmovsd  %xmm6, (%rsi,%rbx,8)    # y[i] = result
    add     $1, %rbx
    cmp     %rdi, %rbx
    jl      .Louter

    vzeroupper                      # safety for SSE-using callers
    pop     %rbx
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
