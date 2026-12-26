# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product: y[i] = sum_k val[k] * x[col[k]].
# GNU assembler, AT&T syntax, System V AMD64, Linux.
# AVX/AVX2 (256-bit), no AVX-512.
#
# NOTE on the gather: the AVX2 instruction VPGATHERQQ is emitted as raw
# encoded bytes because raw bytes are syntax-independent.  The byte
# sequence below is exactly:
#
#     vpgatherqq %ymm1, (%r12,%ymm5,8), %ymm0
#
# i.e. Intel: VPGATHERQQ ymm1, m256y [r12 + ymm5*8], ymm0
# (VEX.256.66.0F38.W1 A1 /r; dest = ymm1, mask = ymm0, vsib index = ymm5).
# dest ymm1, mask ymm0 and index ymm5 are pairwise distinct, as required.
# (Opcode A1, not 91: 91/W1 is VPGATHERDD with qword *indices* but dword
# *data*; the qword-index/qword-data form VPGATHERQQ is A1.)

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    # Save callee-saved registers (6 pushes; entry rsp%16 == 8 stays 8,
    # then sub $8 makes the body 16-byte aligned).
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp

    # 7th argument y sits at 8(%rsp) on entry (just above the return
    # address); after 6 pushes (48 bytes) + sub $8 it is at 64(%rsp).
    mov  64(%rsp), %r14            # r14 = y (write pointer, &y[i])

    # r15 = y + 8*nrows (one past the end of y); outer loop runs while
    # r14 != r15.  nrows >= 1, so no zero-trip special case is needed.
    mov  %rdi, %r15
    shl  $3, %r15
    add  %r14, %r15

    # Permanent register map:
    mov  %rdx, %rbx                # rbx = rowptr (points at rowptr[i])
    mov  %rcx, %r13                # r13 = col   (byte base pointer)
    mov  %r8,  %rbp                # rbp = val   (byte base pointer)
    mov  %r9,  %r12                # r12 = x     (byte base pointer)
    # rsi (ncols) is unused: x is only ever addressed through the valid
    # column indices col[k] supplied by the caller.

.Lrowloop:
    # ---- per-row setup ----
    mov  (%rbx),   %rax            # rax = k = rowptr[i]   (element index)
    mov  8(%rbx),  %r11            # r11 = rowptr[i+1]     (element index)
    vxorpd %ymm3, %ymm3, %ymm3     # ymm3: 4-wide vector accumulator
    vxorpd %xmm4, %xmm4, %xmm4     # xmm4: scalar accumulator for the tail

    # Initial guard: skip straight to the scalar tail for rows with
    # fewer than 4 nonzeros (covers empty rows and 1-3 element rows).
    lea  4(%rax), %r10
    cmp  %r11, %r10
    ja   .Ltail                    # rax+4 > r11  ->  vector loop cannot run

    # ---- Phase A: vector loop, 4 elements per iteration ----
.Lvec:
    vpcmpeqq %ymm0, %ymm0, %ymm0          # refresh all-ones mask each pass
                                          # (the gather modifies the mask!)
    vmovups (%r13,%rax,8), %ymm5          # 4 qword column indices col[k..k+3]
    .byte 0xC4, 0xC2, 0xFD, 0xA1, 0x0C, 0xEC   # vpgatherqq ymm1,(r12+ymm5*8),ymm0
                                          # ymm1 = x[col[k] .. col[k+3]]
    vmovupd (%rbp,%rax,8), %ymm2          # 4 val[k] doubles (unaligned)
    vmulpd  %ymm1, %ymm2, %ymm2           # products
    vaddpd  %ymm2, %ymm3, %ymm3           # accumulate
    add  $4, %rax
    lea  4(%rax), %r10
    cmp  %r11, %r10
    jbe  .Lvec                            # rax+4 <= r11 -> continue vector loop

    # ---- Phase B: scalar tail over the remaining 0..3 elements ----
.Ltail:
    cmp  %r11, %rax
    jae  .Lrowend                         # rax >= r11 -> row finished
    mov  (%r13,%rax,8), %r10              # column index c = col[k]
    vmovsd (%r12,%r10,8), %xmm1           # x[c]
    vmovsd (%rbp,%rax,8), %xmm2           # val[k]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm4, %xmm4
    inc  %rax
    jmp  .Ltail

.Lrowend:
    # ---- per-row epilogue: horizontal sum + tail, store y[i] ----
    vextractf128 $1, %ymm3, %xmm2         # high 128-bit lane (elements 2,3)
    vaddpd  %xmm3, %xmm2, %xmm2           # (a0+a2, a1+a3)
    vhaddpd %xmm2, %xmm2, %xmm3           # both lanes = a0+a1+a2+a3
    vaddsd  %xmm4, %xmm3, %xmm3           # add scalar-tail contribution
    vmovsd  %xmm3, (%r14)                 # y[i] = row sum (0.0 for empty rows)
    add  $8, %r14                         # next y element
    add  $8, %rbx                         # next rowptr entry
    cmp  %r15, %r14
    jne  .Lrowloop

    vzeroupper                            # hygiene; all VEX-encoded anyway
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size spmv, .-spmv
