# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# Args (System V AMD64):
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# Computes for t in 0..tsteps-1:
#   for i in 1..n-2, j in 1..n-2:
#     B[i,j] = 0.2*(A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j])
#   for i in 1..n-2, j in 1..n-2:
#     A[i,j] = 0.2*(B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j])

.globl jacobi2d
.type jacobi2d, @function

.section .rodata
.align 32
const_point2:
    .double 0.2, 0.2, 0.2, 0.2

.text

# jacobi_pass: internal helper (not exported)
#   rdi = src pointer
#   rsi = dst pointer
#   rdx = n
# Uses ymm0 = broadcast 0.2 (set by caller before first call, preserved)
# Clobbers: rax, rcx, r8, r9, r10, r11, ymm1-ymm5
.type jacobi_pass, @function
jacobi_pass:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdx, %r14              # r14 = n
    movq %rdi, %r12               # r12 = src base
    movq %rsi, %r13               # r13 = dst base

    movq %r14, %r15
    subq $2, %r15                 # r15 = n-2 (last valid index inclusive)

    movq $1, %rbx                 # rbx = i, start at 1
    cmpq %r15, %rbx
    jg .Lpass_ret

.Lpass_i_loop:
    cmpq %r15, %rbx
    jg .Lpass_ret

    # row pointers: row i in src: src + i*n
    movq %rbx, %rax
    imulq %r14, %rax              # rax = i*n
    leaq (%r12,%rax,8), %rcx      # rcx = &src[i*n]  (row i)
    leaq (%rcx,%r14,8), %rdx      # rdx = &src[(i+1)*n] (row i+1)
    movq %r14, %r9
    negq %r9
    leaq (%rcx,%r9,8), %r11       # r11 = &src[(i-1)*n] (row i-1)

    # dst row pointer
    leaq (%r13,%rax,8), %r10      # r10 = &dst[i*n] (row i)

    movq $1, %r8                  # r8 = j

.Lpass_j_vec:
    movq %r8, %r9
    addq $3, %r9
    cmpq %r15, %r9
    jg .Lpass_j_scalar

    vmovupd (%rcx,%r8,8), %ymm1          # center: src[i, j..j+3]
    leaq -8(%rcx,%r8,8), %rax
    vmovupd (%rax), %ymm2                  # left: src[i, j-1..j+2]
    leaq 8(%rcx,%r8,8), %rax
    vmovupd (%rax), %ymm3                  # right: src[i, j+1..j+4]
    vmovupd (%rdx,%r8,8), %ymm4            # down: src[i+1, j..j+3]
    vmovupd (%r11,%r8,8), %ymm5            # up: src[i-1, j..j+3]

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r10,%r8,8)

    addq $4, %r8
    jmp .Lpass_j_vec

.Lpass_j_scalar:
    cmpq %r15, %r8
    jg .Lpass_i_next

    vmovsd (%rcx,%r8,8), %xmm1
    leaq -8(%rcx,%r8,8), %rax
    vmovsd (%rax), %xmm2
    leaq 8(%rcx,%r8,8), %rax
    vmovsd (%rax), %xmm3
    vmovsd (%rdx,%r8,8), %xmm4
    vmovsd (%r11,%r8,8), %xmm5

    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1

    vmovsd %xmm1, (%r10,%r8,8)

    incq %r8
    jmp .Lpass_j_scalar

.Lpass_i_next:
    incq %rbx
    jmp .Lpass_i_loop

.Lpass_ret:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size jacobi_pass, .-jacobi_pass

jacobi2d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $8, %rsp          # align stack (5 pushes + this = even 64-byte alignment adjustments)

    # Check n >= 3 and tsteps >= 1 (guaranteed by spec, but guard anyway)
    cmpq $1, %rdi
    jl .Ldone_all
    cmpq $3, %rsi
    jl .Ldone_all

    movq %rdi, %r15        # r15 = tsteps
    movq %rsi, %r14        # r14 = n
    movq %rdx, %r12        # r12 = A
    movq %rcx, %r13        # r13 = B

    vbroadcastsd const_point2(%rip), %ymm0   # ymm0 = 0.2 everywhere

    xorq %rbx, %rbx        # rbx = t = 0
.Ltstep_loop:
    cmpq %r15, %rbx
    jge .Ldone_all

    # ---- Pass 1: compute B from A ----
    movq %r12, %rdi        # src = A
    movq %r13, %rsi        # dst = B
    movq %r14, %rdx        # n
    call jacobi_pass

    # ---- Pass 2: compute A from B ----
    movq %r13, %rdi        # src = B
    movq %r12, %rsi        # dst = A
    movq %r14, %rdx        # n
    call jacobi_pass

    incq %rbx
    jmp .Ltstep_loop

.Ldone_all:
    addq $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size jacobi2d, .-jacobi2d
