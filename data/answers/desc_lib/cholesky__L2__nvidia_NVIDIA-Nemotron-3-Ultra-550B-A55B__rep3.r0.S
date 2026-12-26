.section .text
.globl cholesky
.type cholesky, @function
cholesky:
    .cfi_startproc
    pushq %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq %r12
    .cfi_def_cfa_offset 24
    .cfi_offset %r12, -24
    pushq %r13
    .cfi_def_cfa_offset 32
    .cfi_offset %r13, -32
    pushq %r14
    .cfi_def_cfa_offset 40
    .cfi_offset %r14, -40
    pushq %r15
    .cfi_def_cfa_offset 48
    .cfi_offset %r15, -48

    movq %rdi, %r12          # n
    movq %rsi, %r13          # A
    leaq (,%r12,8), %r14     # stride = n * 8
    xorq %rbx, %rbx          # k = 0
    movq %r13, %r15          # row_k = A
    xorq %rax, %rax          # return value = 0

.Lloop_k:
    cmpq %r12, %rbx
    jge .Lsuccess

    # Diagonal computation: sum_{j=0}^{k-1} row_k[j]^2
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator
    xorq %rdx, %rdx              # j = 0
    cmpq $4, %rbx
    jl .Ldiag_scalar

.Ldiag_vector:
    vmovupd (%r15,%rdx,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rdx
    cmpq %rbx, %rdx
    jl .Ldiag_vector

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ldiag_scalar:
    cmpq %rbx, %rdx
    jge .Ldiag_done
.Ldiag_scalar_loop:
    vmovsd (%r15,%rdx,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    cmpq %rbx, %rdx
    jl .Ldiag_scalar_loop

.Ldiag_done:
    # diag = A[k][k] - sum
    vmovsd (%r15,%rbx,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm1   # xmm1 = xmm1 - xmm0
    # check if diag <= 0
    vxorpd %xmm2, %xmm2, %xmm2   # zero
    vucomisd %xmm2, %xmm1        # compare diag with 0
    jbe .Lnot_positive_definite  # if diag <= 0
    # compute sqrt
    vsqrtsd %xmm1, %xmm1, %xmm1  # xmm1 = sqrt(xmm1)
    # store back to diagonal
    vmovsd %xmm1, (%r15,%rbx,8)
    # save diag in xmm3 for column updates
    vmovapd %xmm1, %xmm3

    # Column updates for i = k+1 to n-1
    movq %rbx, %r8
    incq %r8                     # i = k+1
    cmpq %r12, %r8
    jge .Lnext_k
    leaq (%r15,%r14), %r9        # row_i = row_k + stride (i = k+1)

.Lcol_loop:
    # dot product of row_i[0..k-1] and row_k[0..k-1]
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rdx, %rdx
    cmpq $4, %rbx
    jl .Ldot_scalar

.Ldot_vector:
    vmovupd (%r9,%rdx,8), %ymm1
    vmovupd (%r15,%rdx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rdx
    cmpq %rbx, %rdx
    jl .Ldot_vector

    # Horizontal sum
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ldot_scalar:
    cmpq %rbx, %rdx
    jge .Ldot_done
.Ldot_scalar_loop:
    vmovsd (%r9,%rdx,8), %xmm1
    vmovsd (%r15,%rdx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    cmpq %rbx, %rdx
    jl .Ldot_scalar_loop

.Ldot_done:
    # load current A[i][k]
    vmovsd (%r9,%rbx,8), %xmm2
    vsubsd %xmm2, %xmm0, %xmm2   # xmm2 = xmm2 - xmm0
    vdivsd %xmm2, %xmm3, %xmm2   # xmm2 = xmm2 / xmm3 (diag)
    vmovsd %xmm2, (%r9,%rbx,8)   # store L[i][k]

    addq %r14, %r9               # row_i += stride
    incq %r8
    cmpq %r12, %r8
    jl .Lcol_loop

.Lnext_k:
    incq %rbx
    addq %r14, %r15              # row_k += stride
    jmp .Lloop_k

.Lnot_positive_definite:
    movq %rbx, %rax
    incq %rax
    jmp .Lreturn

.Lsuccess:
    xorq %rax, %rax

.Lreturn:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .cfi_endproc
.size cholesky, .-cholesky
