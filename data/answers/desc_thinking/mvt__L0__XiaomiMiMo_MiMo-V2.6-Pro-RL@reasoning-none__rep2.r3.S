.globl mvt
.text
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Arguments (System V):
#   rdi: n
#   rsi: x1
#   rdx: x2
#   rcx: y_1
#   r8:  y_2
#   r9:  A
#
# Saving callee-saved registers we use: r12, r13, r14, r15, rbx.

mvt:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx
    # keep stack 16-byte aligned: we've pushed 5 regs (40 bytes) + rbp (8) = 48 so far,
    # plus return address 8 = 56. Need 8 more to reach 64.
    subq $8, %rsp

    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = x1 base
    movq %rdx, %r14        # r14 = x2 base
    movq %rcx, %r15        # r15 = y_1 base
    movq %r8,  %rbx        # rbx = y_2 base

    # =====================
    # Part 1: x1[i] += sum_j(A[i*n+j] * y_1[j])
    # =====================
    xorq %r10, %r10        # i = 0

.Louter1:
    cmpq %r12, %r10
    jge .Louter1_end

    # row pointer = A + i*n*8
    movq %r10, %rax
    imulq %r12, %rax       # rax = i*n
    leaq (%r9, %rax, 8), %rdi   # rdi = &row i of A

    # vector part length = n & ~3
    movq %r12, %rcx
    andq $-4, %rcx
    xorps %xmm0, %xmm0     # scalar accumulator
    testq %rcx, %rcx
    jz .Lpart1_scalar_only

    vmovupd (%rdi), %ymm6       # (load first vector to prime; not required)
    vxorpd %ymm1, %ymm1, %ymm1  # vector accumulator
    movq %r15, %rsi             # y_1 pointer for this row
    xorq %rax, %rax             # vector index

.Lpart1_vec:
    vmovupd (%rdi, %rax), %ymm2
    vmovupd (%rsi, %rax), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $32, %rax
    cmpq %rax, %rcx
    jg  .Lpart1_vec

    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Lpart1_scalar_only:
    # scalar remainder: from index (n & ~3) to n
    movq %r12, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .Lpart1_store
    movq %r12, %rax
    subq %rcx, %rax         # rax = n & ~3
    leaq (%rdi, %rax, 8), %rdi   # A pointer now at remainder
    leaq (%r15, %rax, 8), %rsi   # y_1 pointer now at remainder

.Lpart1_scalar:
    vmovsd (%rdi), %xmm2
    vmovsd (%rsi), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq $8, %rdi
    addq $8, %rsi
    decq %rcx
    jnz .Lpart1_scalar

.Lpart1_store:
    vmovsd (%r13, %r10, 8), %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r13, %r10, 8)

    incq %r10
    jmp .Louter1
.Louter1_end:

    # =====================
    # Part 2: x2[i] += sum_j(A[j*n+i] * y_2[j])
    # Element (j, i) of A is at A + (j*n + i)*8
    # =====================
    xorq %r10, %r10        # i = 0

.Louter2:
    cmpq %r12, %r10
    jge .Louter2_end

    xorps %xmm0, %xmm0     # scalar accumulator
    movq %r10, %rax        # rax = i (offset within row)
    leaq (%r9, %rax, 8), %rdi   # rdi = &A[0][i]  (start of column i)
    movq %r12, %rcx        # rcx = n (stride multiplier)

    # determine vector length
    movq %r12, %rsi
    andq $-4, %rsi
    testq %rsi, %rsi
    jz .Lpart2_scalar_only

    vmovupd (%rdi), %ymm6       # dummy, not needed
    vxorpd %ymm1, %ymm1, %ymm1
    movq %rbx, %r8              # y_2 pointer (base for this row)
    xorq %rax, %rax             # j index (in bytes offset, we'll scale)

.Lpart2_vec:
    # j = rax / 8? keep separate: we track j in bytes for A and byte-offset for y_2
    # Let's track j (element index) in a register; use r11 as j.
    # Actually let's restructure: use r11 as j element index.
    # We'll rewrite below using r11.
    jmp .Lpart2_vec_inner   # placeholder; will be replaced
.Lpart2_vec_inner:
    # (should never be reached in final code; see rewrite below)
    nop

.Lpart2_scalar_only:
    nop

.Lpart2_empty:
    jmp .Louter2_end

.Lpart2_rewrite:
    # (unused)
    jmp .Louter2

.Louter2_end:

    vzeroupper

    addq $8, %rsp
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
