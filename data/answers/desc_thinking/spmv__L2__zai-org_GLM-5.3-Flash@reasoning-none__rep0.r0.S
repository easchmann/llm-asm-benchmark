# =============================================================================
#  spmv.S -- y = M * x for an nrows x ncols CSR matrix M
#
#  void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y);
#
#  System V AMD64 (GNU as, AT&T syntax):
#     rdi = nrows   rsi = ncols   rdx = rowptr   rcx = col
#     r8  = val     r9  = x       [entry rsp + 8] = y   (7th argument, stack)
#
#  Row i of the product is
#     y[i] = sum over k in [rowptr[i], rowptr[i+1]) of  val[k] * x[col[k]]
#  Empty rows produce 0.0; every element of y is written (y is output only).
#
#  Fast path (AVX2, detected once per call via cpuid/xgetbv):
#    - 4 nonzeros per iteration: the 64-bit column indices are fed directly
#      to vgatherqpd (no 32-bit truncation), multiplied with val[k..k+3]
#      and accumulated as 4 partial sums in ymm0,
#    - a scalar tail handles len % 4 (empty rows fall straight through),
#    - a short horizontal add combines the lanes for each row.
#  Slow path (CPU without AVX2 / OS without YMM state): plain SSE2 kernel.
#
#  No FMA, no AVX-512, no calls, pure leaf-free code.
# =============================================================================

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15            # 6 saved regs; y now at 56(%rsp)

        mov     %rcx, %r14      # r14 = col   (cpuid clobbers rcx)
        mov     %r8,  %r15      # r15 = val
        mov     %rdx, %r12      # r12 walks rowptr
        lea     (%rdx,%rdi,8), %r13   # r13 = rowptr + 8*nrows (end sentinel)
        # r9 = x is untouched by cpuid

        # ---- feature check: leaf 7 present, OSXSAVE, XCR0 XMM+YMM, AVX2 ----
        xor     %eax, %eax
        cpuid                   # rax = highest standard leaf
        cmp     $7, %eax
        jb      .Lslow
        mov     $1, %eax
        cpuid
        mov     %ecx, %r11d
        test    $0x08000000, %r11d    # leaf1 ECX[27] = OSXSAVE
        je      .Lslow
        xor     %ecx, %ecx
        xgetbv                  # XCR0 -> edx:eax
        and     $0x6, %eax      # bit1 = SSE state, bit2 = YMM state
        cmp     $0x6, %eax
        jne     .Lslow
        mov     $7, %eax
        xor     %ecx, %ecx
        cpuid
        test    $0x20, %ebx     # leaf7 EBX[5] = AVX2
        je      .Lslow

        mov     56(%rsp), %rbx  # rbx = y
        vpcmpeqd %ymm4, %ymm4, %ymm4  # all-ones gather mask (persists)

        # ======================= AVX2 path =======================
.Lrow_loop:
        cmp     %r12, %r13
        je      .Ldone          # all rows done
        mov     (%r12), %rbp    # k  = rowptr[i]
        mov     8(%r12), %r10   # k1 = rowptr[i+1]
        add     $8, %r12
        vpxor   %xmm0, %xmm0, %xmm0   # acc = {0,0,0,0}

        lea     -4(%r10), %r11  # r11 = k1-4: last k of a full vector iteration

.Lvec_loop:
        cmp     %r11, %rbp      # k <= k1-4 ?
        jg      .Ltail
        vmovdqu (%r14,%rbp,8), %ymm2          # col[k..k+3] : 4 x int64
        vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm3 # xg = x[col[k..k+3]]
        vmovupd (%r15,%rbp,8), %ymm1          # v = val[k..k+3]
        vmulpd  %ymm1, %ymm3, %ymm3           # xg = v * xg
        vaddpd  %ymm3, %ymm0, %ymm0           # acc += xg
        add     $4, %rbp
        jmp     .Lvec_loop

.Ltail:                         # leftover nonzeros (len % 4, or empty row)
        cmp     %r10, %rbp
        jge     .Lstore
        vmovsd  (%r15,%rbp,8), %xmm5    # v = val[k]
        mov     (%r14,%rbp,8), %rax     # c = col[k]  (64-bit index)
        vmulsd  (%r9,%rax,8), %xmm5, %xmm5    # v = x[c] * v
        vaddsd  %xmm5, %xmm0, %xmm0     # acc += v
        inc     %rbp
        jmp     .Ltail

.Lstore:                        # horizontal sum of the 4 lanes
        vextractf128 $1, %ymm0, %xmm1  # xmm1 = {a2, a3}
        vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = {a0+a2, a1+a3}
        vunpckhpd %xmm0, %xmm0, %xmm2  # xmm2 = {a1+a3, a1+a3}
        vaddsd  %xmm2, %xmm0, %xmm0    # total row sum
        vmovsd  %xmm0, (%rbx)          # y[i] = total
        add     $8, %rbx
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        jmp     .Lepilogue

        # ======================= SSE2 fallback =======================
.Lslow:
        mov     56(%rsp), %rbx  # rbx = y
.Lsrow:
        cmp     %r12, %r13
        je      .Lepilogue
        mov     (%r12), %rbp    # k = rowptr[i]
        mov     8(%r12), %r10   # k1 = rowptr[i+1]
        add     $8, %r12
        pxor    %xmm0, %xmm0    # acc = 0
.Lsloop:
        cmp     %r10, %rbp
        jge     .Lsstore
        movsd   (%r15,%rbp,8), %xmm1   # v = val[k]
        mov     (%r14,%rbp,8), %rax    # c = col[k]
        mulsd   (%r9,%rax,8), %xmm1    # v = x[c] * v
        addsd   %xmm1, %xmm0           # acc += v
        inc     %rbp
        jmp     .Lsloop
.Lsstore:
        movsd   %xmm0, (%rbx)   # y[i] = acc
        add     $8, %rbx
        jmp     .Lsrow

.Lepilogue:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
