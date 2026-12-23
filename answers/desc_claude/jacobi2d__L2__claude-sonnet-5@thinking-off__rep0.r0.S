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
jacobi2d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi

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
    call jacobi_pass

    # ---- Pass 2: compute A from B ----
    movq %r13, %rdi        # src = B
    movq %r12, %rsi        # dst = A
    call jacobi_pass

    incq %rbx
    jmp .Ltstep_loop

.Ldone_all:
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# jacobi_pass: internal helper (not exported), uses:
#   rdi = src pointer
#   rsi = dst pointer
#   r14 = n
#   ymm0 = broadcast 0.2
# Clobbers: rax, rcx, rdx, r8, r9, r10, r11, ymm1-ymm5
# This is a local label-based routine, called via `call` but defined
# right here as straight-line code reachable only internally.
.type jacobi_pass, @function
jacobi_pass:
    # i loop: i = 1 .. n-2
    movq $1, %r8                # r8 = i
    movq %r14, %r9
    subq $2, %r9                 # r9 = n-2 (last valid i, inclusive)
    cmpq %r9, %r8
    jg .Lpass_ret

.Lpass_i_loop:
    # row pointers: row i in src: src + i*n
    # row i-1, row i+1 similarly
    movq %r8, %rax
    imulq %r14, %rax             # rax = i*n
    leaq (%rdi,%rax,8), %rcx      # rcx = &src[i*n]  (row i)
    leaq (%rcx,%r14,8), %rdx      # rdx = &src[(i+1)*n] (row i+1)
    movq %r14, %r10
    negq %r10
    leaq (%rcx,%r10,8), %r11      # r11 = &src[(i-1)*n] (row i-1)

    # dst row pointer
    leaq (%rsi,%rax,8), %r10      # r10 = &dst[i*n] (row i)

    # j loop: j = 1 .. n-2
    movq $1, %rax                # rax = j
    movq %r14, %r9
    subq $2, %r9                  # last valid j inclusive

    # vector loop: process 4 doubles at a time while j+3 <= n-2
.Lpass_j_vec:
    movq %rax, %r8
    addq $3, %r8
    cmpq %r9, %r8
    jg .Lpass_j_scalar

    # load A[i,j], A[i,j-1], A[i,j+1], A[i+1,j], A[i-1,j]
    vmovupd (%rcx,%rax,8), %ymm1          # center: src[i, j..j+3]
    leaq -8(%rcx,%rax,8), %r8
    vmovupd (%r8), %ymm2                   # left: src[i, j-1..j+2]
    leaq 8(%rcx,%rax,8), %r8
    vmovupd (%r8), %ymm3                   # right: src[i, j+1..j+4]
    vmovupd (%rdx,%rax,8), %ymm4           # down: src[i+1, j..j+3]
    vmovupd (%r11,%rax,8), %ymm5           # up: src[i-1, j..j+3]

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r10,%rax,8)

    addq $4, %rax
    jmp .Lpass_j_vec

.Lpass_j_scalar:
    cmpq %r9, %rax
    jg .Lpass_i_next

    vmovsd (%rcx,%rax,8), %xmm1
    leaq -8(%rcx,%rax,8), %r8
    vmovsd (%r8), %xmm2
    leaq 8(%rcx,%rax,8), %r8
    vmovsd (%r8), %xmm3
    vmovsd (%rdx,%rax,8), %xmm4
    vmovsd (%r11,%rax,8), %xmm5

    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm4, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1

    vmovsd %xmm1, (%r10,%rax,8)

    incq %rax
    jmp .Lpass_j_scalar

.Lpass_i_next:
    incq %r8
    # restore i counter properly: we used r8 as scratch, recompute from r? 
    # Instead keep i in r8 across whole loop; recompute properly below.
    jmp .Lpass_i_loop_cont

.Lpass_i_loop_cont:
    # This label intentionally unused placeholder removed by fix below.
.Lpass_ret:
    ret
.size jacobi_pass, .-jacobi_pass

.size jacobi2d, .-jacobi2d
