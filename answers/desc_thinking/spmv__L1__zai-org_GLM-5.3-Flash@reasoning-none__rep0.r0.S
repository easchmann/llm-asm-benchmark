/* call-id: 128674 */
# ---------------------------------------------------------------------------
# spmv.S -- y = A * x for a matrix in CSR format (AVX2, qword gathers)
#
#   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#             const double *val, const double *x, double *y);
#
#   for each row i:
#       y[i] = sum_{k = rowptr[i] .. rowptr[i+1]-1}  val[k] * x[col[k]]
#
# System V AMD64 (Linux):
#   args: nrows=%rdi  ncols=%rsi  rowptr=%rdx  col=%rcx  val=%r8  x=%r9
#         y = 8(%rsp) (7th argument, on the stack)
# ---------------------------------------------------------------------------

        .text
        .globl  spmv
        .type   spmv,@function
        .align  16
spmv:
        movq    8(%rsp), %r10           # %r10 = y
        pushq   %rbx                    # save callee-saved registers
        pushq   %r12
        pushq   %r15
        movq    %r8,  %rbx              # %rbx = val base
        movq    %rcx, %r15              # %r15 = col base
                                        # %r9 = x base (gather base)
                                        # %rdi = rows remaining (counter)

.Lrow_loop:
        testq   %rdi, %rdi              # rows left?
        jle     .Ldone

        movq    (%rdx), %r11            # start = rowptr[i]
        movq    8(%rdx), %r12           # end   = rowptr[i+1]
        leaq    (%r15,%r11,8), %rcx     # %rcx = &col[start]
        leaq    (%rbx,%r11,8), %r8      # %r8  = &val[start]
        subq    %r11, %r12              # %r12 = number of nonzeros in row
        addq    $8, %rdx                # advance to next rowptr entry

        vpxor   %xmm0, %xmm0, %xmm0     # vector accumulator 1 = 0
        vpxor   %xmm1, %xmm1, %xmm1     # vector accumulator 2 = 0
        movq    %r12, %rax              # %rax = nonzeros left in this row

        # ---- 8 nonzeros per iteration (two 4-wide gathers) ----------------
.Lvec8:
        cmpq    $8, %rax
        jb      .Lvec4
        vmovdqu (%rcx), %ymm4           # 4 column indices
        vmovdqu 32(%rcx), %ymm6         # next 4 column indices
        vmovupd (%r8), %ymm2            # 4 values
        vmovupd 32(%r8), %ymm3          # next 4 values
        vpcmpeqd %ymm5, %ymm5, %ymm5    # gather mask/source <- all ones
        vgatherqpd %ymm5, (%r9,%ymm4,8), %ymm5   # ymm5 = x[col[k .. k+3]]
        vmulpd  %ymm2, %ymm5, %ymm2     # products: val * x[col]
        vpcmpeqd %ymm5, %ymm5, %ymm5    # gather mask/source <- all ones
        vgatherqpd %ymm5, (%r9,%ymm6,8), %ymm5   # ymm5 = x[col[k+4 .. k+7]]
        vmulpd  %ymm3, %ymm5, %ymm3     # products: val * x[col]
        addq    $64, %rcx
        addq    $64, %r8
        subq    $8, %rax
        vaddpd  %ymm2, %ymm0, %ymm0     # acc1 += products
        vaddpd  %ymm3, %ymm1, %ymm1     # acc2 += products
        jmp     .Lvec8

        # ---- remaining multiples of 4 (one gather per iteration) -----------
.Lvec4:
        cmpq    $4, %rax
        jb      .Ltail
        vmovdqu (%rcx), %ymm4
        vmovupd (%r8), %ymm2
        vpcmpeqd %ymm5, %ymm5, %ymm5
        vgatherqpd %ymm5, (%r9,%ymm4,8), %ymm5   # ymm5 = x[col[k .. k+3]]
        addq    $32, %rcx
        addq    $32, %r8
        subq    $4, %rax
        vmulpd  %ymm2, %ymm5, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        jmp     .Lvec4

        # ---- scalar remainder (fewer than 4 nonzeros) ----------------------
.Ltail:
        vpxor   %xmm3, %xmm3, %xmm3     # scalar accumulator = 0
        testq   %rax, %rax
        je      .Lstore
.Lsc_loop:
        movq    (%rcx), %r11            # column index
        vmovsd  (%r8), %xmm2            # value
        vmulsd  (%r9,%r11,8), %xmm2, %xmm2   # val * x[col]
        vaddsd  %xmm2, %xmm3, %xmm3
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rax
        jne     .Lsc_loop

        # ---- reduce all partial sums and store y[i] ------------------------
.Lstore:
        vaddpd  %ymm1, %ymm0, %ymm0     # fold the two vector accumulators
        vextractf128 $1, %ymm0, %xmm1   # high two lanes
        vaddpd  %xmm1, %xmm0, %xmm0     # fold high into low two lanes
        vhaddpd %xmm0, %xmm0, %xmm0     # total sum in lane 0
        vaddsd  %xmm3, %xmm0, %xmm0     # add scalar remainder
        vmovsd  %xmm0, (%r10)           # y[i] = sum
        addq    $8, %r10                # next output element
        decq    %rdi                    # next row
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r12
        popq    %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
