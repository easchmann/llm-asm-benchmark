.section .text
.globl syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
# rdx = C, rcx = A

syrk:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r15          # n
    movq  %rsi, %r14          # m

    # We'll compute row by row, i from 0 to n-1
    xorq  %r12, %r12          # i = 0

.Lrow_loop:
    cmpq  %r15, %r12
    jge   .Ldone

    # compute base pointers for row i in C and A
    movq  %r12, %rax
    imulq %r15, %rax          # i*n
    leaq  (%rdx,%rax,8), %r13 # C_i = C + i*n*8
    movq  %r12, %rax
    imulq %r14, %rax          # i*m
    leaq  (%rcx,%rax,8), %rbx # A_i = A + i*m*8

    # for j from 0 to i
    xorq  %rsi, %rsi          # j = 0

.Lcol_loop:
    cmpq  %r12, %rsi
    jg    .Lnext_row

    # compute pointer to A_j = A + j*m
    movq  %rsi, %rax
    imulq %r14, %rax
    leaq  (%rcx,%rax,8), %r8  # A_j

    # dot = sum_{k=0}^{m-1} A_i[k] * A_j[k]
    vxorpd %ymm2, %ymm2, %ymm2  # zero accumulator (4 doubles)
    xorq   %r9, %r9           # k = 0

    # Check if m >= 4 for vector processing
    cmpq   $4, %r14
    jl     .Lscalar_dot

    # Vector loop for chunks of 4
.Ldot_loop:
    cmpq  %r14, %r9
    jge   .Ldot_done
    # Check if we have at least 4 elements remaining
    movq  %r14, %rax
    subq  %r9, %rax
    cmpq  $4, %rax
    jl    .Lscalar_tail

    vmovupd (%rbx,%r9,8), %ymm3   # A_i[k:k+4]
    vmovupd (%r8,%r9,8), %ymm4    # A_j[k:k+4]
    vfmadd231pd %ymm3, %ymm4, %ymm2
    addq   $4, %r9
    jmp    .Ldot_loop

.Lscalar_tail:
    # Handle remaining elements scalar
.Lscalar_dot:
    cmpq  %r14, %r9
    jge   .Ldot_done
    movsd (%rbx,%r9,8), %xmm3
    movsd (%r8,%r9,8), %xmm4
    mulsd %xmm3, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    incq  %r9
    jmp   .Lscalar_dot

.Ldot_done:
    # horizontal sum of ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm2, %xmm3, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    movsd  %xmm2, %xmm4          # xmm4 = dot product

    # C[i][j] = beta*C[i][j] + alpha*dot
    movq  %rsi, %rax
    imulq %r15, %rax
    leaq  (%rdx,%rax,8), %r10    # &C[i][j]
    movsd (%r10), %xmm5          # C[i][j]
    mulsd %xmm1, %xmm5           # beta*C[i][j]
    mulsd %xmm0, %xmm4           # alpha*dot
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r10)          # store back

    incq  %rsi
    jmp   .Lcol_loop

.Lnext_row:
    incq  %r12
    jmp   .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size syrk, .-syrk
