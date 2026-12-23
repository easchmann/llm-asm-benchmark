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
    jae .Lsuccess            # if k >= n, done

    # Diagonal computation: sum_{j=0}^{k-1} row_k[j]^2
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator
    movq %rbx, %rcx
    shrq $2, %rcx                # number of vector iterations (k/4)
    testq %rcx, %rcx
    jz .Ldiag_scalar_entry
    xorq %rdx, %rdx              # index = 0
.Ldiag_vector:
    vmovupd (%r15,%rdx,8), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rdx
    decq %rcx
    jnz .Ldiag_vector

.Ldiag_scalar_entry:
    # remainder: k % 4 elements starting at %rdx
    movq %rbx, %rcx
    andq $3, %rcx
    jz .Ldiag_hsum
.Ldiag_scalar_loop:
    vmovsd (%r15,%rdx,8), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    decq %rcx
    jnz .Ldiag_scalar_loop

.Ldiag_hsum:
    # Horizontal sum of ymm0 -> xmm0 (low 64 bits)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # diag = A[k][k] - sum
    vmovsd (%r15,%rbx,8), %xmm1
    vsubsd %xmm0, %xmm1, %xmm1   # xmm1 = A[k][k] - sum
    # check if diag <= 0
    vxorpd %xmm2, %xmm2, %xmm2   # zero
    vucomisd %xmm2, %xmm1        # compare diag with 0
    jbe .Lnot_positive_definite  # if diag <= 0 (or unordered)
    # compute sqrt
    vsqrtsd %xmm1, %xmm1, %xmm1  # xmm1 = sqrt(diag)
    # store back to diagonal
    vmovsd %xmm1, (%r15,%rbx,8)
    # save diag in xmm3 for column updates
    vmovapd %xmm1, %xmm3

    # Column updates for i = k+1 to n-1
    movq %rbx, %r8
    incq %r8                     # i = k+1
    cmpq %r12, %r8
    jae .Lnext_k                 # if i >= n, skip
    leaq (%r15,%r14), %r9        # row_i = row_k + stride (i = k+1)

.Lcol_loop:
    # dot product of row_i[0..k-1] and row_k[0..k-1]
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rbx, %rcx
    shrq $2, %rcx                # number of vector iterations
    testq %rcx, %rcx
    jz .Ldot_scalar_entry
    xorq %rdx, %rdx
.Ldot_vector:
    vmovupd (%r9,%rdx,8), %ymm1
    vmovupd (%r15,%rdx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rdx
    decq %rcx
    jnz .Ldot_vector

.Ldot_scalar_entry:
    movq %rbx, %rcx
    andq $3, %rcx
    jz .Ldot_hsum
.Ldot_scalar_loop:
    vmovsd (%r9,%rdx,8), %xmm1
    vmovsd (%r15,%rdx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rdx
    decq %rcx
    jnz .Ldot_scalar_loop

.Ldot_hsum:
    # Horizontal sum of ymm0 -> xmm0 (low 64 bits)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # load current A[i][k]
    vmovsd (%r9,%rbx,8), %xmm2
    vsubsd %xmm0, %xmm2, %xmm2   # xmm2 = A[i][k] - dot
    vdivsd %xmm3, %xmm2, %xmm2   # xmm2 = xmm2 / diag
    vmovsd %xmm2, (%r9,%rbx,8)   # store L[i][k]

    addq %r14, %r9               # row_i += stride
    incq %r8
    cmpq %r12, %r8
    jb .Lcol_loop                # while i < n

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
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .cfi_endproc
.size cholesky, .-cholesky
