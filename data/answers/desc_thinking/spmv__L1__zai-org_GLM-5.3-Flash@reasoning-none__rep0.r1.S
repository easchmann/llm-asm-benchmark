/* call-id: 579580 */
# ---------------------------------------------------------------------------
# spmv.S -- y = A * x for a CSR matrix.
#
#   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#             const double *val, const double *x, double *y);
#
#   for each row i:
#       y[i] = sum_{k = rowptr[i] .. rowptr[i+1]-1}  val[k] * x[col[k]]
#
# Fixes vs. previous (SIGILL) version:
#   * VGATHERQPD requires the destination register, the mask register
#     (VEX.vvvv) and the VSIB index register to be three DISTINCT
#     registers; using one register as both mask and destination raises
#     #UD on the CPU -> SIGILL.  The gather now uses ymm5 = mask,
#     ymm6 = destination, ymm4 = index, which are always distinct.
#   * A runtime feature check (CPUID + XGETBV) selects the AVX2 gather
#     path only when AVX/YMM state is actually available; otherwise a
#     plain SSE2 fallback runs.  No AVX-512 is used anywhere.
#
# System V AMD64 (Linux):
#   args: nrows=%rdi  ncols=%rsi (unused)  rowptr=%rdx  col=%rcx
#         val=%r8  x=%r9  y = 8(%rsp) (7th argument, on the stack)
#
# Customary registers: rdi = rows remaining, r11 = rowptr cursor,
# rsi = col cursor, r8 = val cursor, r9 = x base, r10 = y cursor.
# Only caller-saved integer registers are clobbered apart from %rbx,
# which is saved/restored because CPUID destroys it.
# ---------------------------------------------------------------------------

        .text
        .globl  spmv
        .type   spmv,@function
        .align  16
spmv:
        movq    8(%rsp), %r10           # r10 = y  (read before any push)
        movq    %rdx, %r11              # r11 = rowptr  (cpuid clobbers rdx/rcx)
        movq    %rcx, %rsi              # rsi = col     (ncols arg is unused)
        pushq   %rbx                    # cpuid clobbers rbx

        # ---------------- detect AVX2 incl. OS YMM-state support --------
        movl    $7, %eax
        xorl    %ecx, %ecx              # subleaf 0
        cpuid                           # ebx bit 5 = AVX2
        testl   $32, %ebx
        je      .Lscalar

        movl    $1, %eax
        cpuid                           # ecx bit 27 = OSXSAVE, bit 28 = AVX
        andl    $0x18000000, %ecx
        cmpl    $0x18000000, %ecx
        jne     .Lscalar

        xorl    %ecx, %ecx              # XCR0 = 0
        xgetbv                          # eax:edx = XCR0
        andl    $6, %eax                # bit1 = XMM state, bit2 = YMM state
        cmpl    $6, %eax
        jne     .Lscalar

        # ---------------- AVX2 gather path ------------------------------
        # Invariant at .LrowA:  rsi = &col[rowptr[i]],  r8 = &val[rowptr[i]],
        #                       r11 = &rowptr[i],  r10 = &y[i], rdi = rows left
        movq    (%r11), %rax            # rowptr[0] = start of row 0
        leaq    (%rsi,%rax,8), %rsi     # col cursor = col + rowptr[0]*8
        leaq    (%r8,%rax,8), %r8       # val cursor = val + rowptr[0]*8
        jmp     .LrowA

.LrowA:
        testq   %rdi, %rdi
        jle     .LdoneA
        movq    (%r11), %rcx            # start = rowptr[i]
        movq    8(%r11), %rax           # end   = rowptr[i+1]
        addq    $8, %r11                # advance rowptr
        subq    %rcx, %rax              # rax = nonzeros in this row

        vpxor   %xmm0, %xmm0, %xmm0     # vector accumulator 1 = 0
        vpxor   %xmm1, %xmm1, %xmm1     # vector accumulator 2 = 0
        vpxor   %xmm3, %xmm3, %xmm3     # scalar accumulator = 0

        # ---- 8 nonzeros per iteration (two 4-wide gathers) ---------------
        # Gather uses distinct registers: index=ymm4, mask=ymm5, dst=ymm6.
        # The gather zeroes mask bits it consumed, so the mask is re-set
        # before every gather.
.LvA8:
        cmpq    $8, %rax
        jb      .LvA4
        vmovdqu (%rsi), %ymm4           # ymm4 = col[k .. k+3]
        vmovupd (%r8), %ymm2            # ymm2 = val[k .. k+3]
        vpcmpeqd %ymm5, %ymm5, %ymm5    # mask = all ones
        vgatherqpd %ymm5, (%r9,%ymm4,8), %ymm6  # ymm6 = x[col[k .. k+3]]
        vmulpd  %ymm6, %ymm2, %ymm2     # val * x[col]
        vmovdqu 32(%rsi), %ymm4         # ymm4 = col[k+4 .. k+7]
        vmovupd 32(%r8), %ymm3          # ymm3 = val[k+4 .. k+7]
        vpcmpeqd %ymm5, %ymm5, %ymm5    # mask = all ones again
        vgatherqpd %ymm5, (%r9,%ymm4,8), %ymm6  # ymm6 = x[col[k+4 .. k+7]]
        vmulpd  %ymm6, %ymm3, %ymm3
        addq    $64, %rsi
        addq    $64, %r8
        subq    $8, %rax
        vaddpd  %ymm2, %ymm0, %ymm0     # acc1 += products
        vaddpd  %ymm3, %ymm1, %ymm1     # acc2 += products
        jmp     .LvA8

        # ---- remaining multiples of 4 ------------------------------------
.LvA4:
        cmpq    $4, %rax
        jb      .LtailA
        vmovdqu (%rsi), %ymm4
        vmovupd (%r8), %ymm2
        vpcmpeqd %ymm5, %ymm5, %ymm5
        vgatherqpd %ymm5, (%r9,%ymm4,8), %ymm6
        vmulpd  %ymm6, %ymm2, %ymm2
        addq    $32, %rsi
        addq    $32, %r8
        subq    $4, %rax
        vaddpd  %ymm2, %ymm0, %ymm0
        jmp     .LvA4

        # ---- scalar remainder (fewer than 4 nonzeros) ---------------------
.LtailA:
        testq   %rax, %rax
        je      .LstoreA
.LscA:
        movq    (%rsi), %rcx            # column index
        vmovsd  (%r8), %xmm2            # value
        vmulsd  (%r9,%rcx,8), %xmm2, %xmm2   # val * x[col]
        vaddsd  %xmm2, %xmm3, %xmm3
        addq    $8, %rsi
        addq    $8, %r8
        decq    %rax
        jne     .LscA

        # ---- reduce all partial sums and store y[i] ------------------------
.LstoreA:
        vaddpd  %ymm1, %ymm0, %ymm0     # fold the two vector accumulators
        vextractf128 $1, %ymm0, %xmm1   # high two lanes
        vaddpd  %xmm1, %xmm0, %xmm0     # fold high into low two lanes
        vhaddpd %xmm0, %xmm0, %xmm0     # total sum in lane 0
        vaddsd  %xmm3, %xmm0, %xmm0     # add scalar remainder
        vmovsd  %xmm0, (%r10)           # y[i] = sum
        addq    $8, %r10
        decq    %rdi
        jmp     .LrowA

.LdoneA:
        vzeroupper
        popq    %rbx
        ret

        # ---------------- portable SSE2-only fallback -----------------------
        # Same algorithm, purely scalar (only SSE2 instructions used).
.Lscalar:
        movq    (%r11), %rax            # rowptr[0]
        leaq    (%rsi,%rax,8), %rsi     # col cursor = col + rowptr[0]*8
        leaq    (%r8,%rax,8), %r8       # val cursor = val + rowptr[0]*8
        jmp     .LScrow
.LScrow:
        testq   %rdi, %rdi
        jle     .LdoneS
        movq    (%r11), %rcx            # start = rowptr[i]
        movq    8(%r11), %rax           # end   = rowptr[i+1]
        addq    $8, %r11
        subq    %rcx, %rax              # rax = nonzeros in this row
        pxor    %xmm0, %xmm0            # accumulator = 0
.LSck:
        testq   %rax, %rax
        je      .LScstore
        movq    (%rsi), %rdx            # column index
        movsd   (%r8), %xmm1            # value
        mulsd   (%r9,%rdx,8), %xmm1     # val * x[col]
        addsd   %xmm1, %xmm0
        addq    $8, %rsi
        addq    $8, %r8
        decq    %rax
        jmp     .LSck
.LScstore:
        movsd   %xmm0, (%r10)           # y[i] = sum
        addq    $8, %r10
        decq    %rdi
        jmp     .LScrow
.LdoneS:
        popq    %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
