.text
.globl bicg
.type bicg, @function

# void bicg(long m, long n, const double *A, double *s,
#           double *q, const double *p, const double *r)
#
# s = A^T * r   (length m)
# q = A * p     (length n)
#
# SysV AMD64 arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   7th arg (r) passed on the stack

bicg:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # 7th argument (r) is at 8(%rsp) on entry; after 5 pushes (40 bytes)
    # it is located at 48(%rsp).
    movq 48(%rsp), %r11          # r11 = r pointer

    # ------------------------------------------------------------
    # Zero the output vector s[0 .. m-1]
    # ------------------------------------------------------------
    mov  %rdi, %rax               # rax = m (counter)
    mov  %rcx, %rbx               # rbx = moving s pointer
    vxorpd %ymm0, %ymm0, %ymm0
.Lzero_vec:
    cmp  $4, %rax
    jb   .Lzero_scalar
    vmovupd %ymm0, (%rbx)
    add  $32, %rbx
    sub  $4, %rax
    jmp  .Lzero_vec
.Lzero_scalar:
    test %rax, %rax
    jz   .Lzero_done
.Lzero_scalar_loop:
    movq $0, (%rbx)
    add  $8, %rbx
    dec  %rax
    jnz  .Lzero_scalar_loop
.Lzero_done:

    # Row stride of A in bytes (m doubles per row)
    leaq (,%rdi,8), %r15

    mov  %rdx, %r13                # r13 = pointer to current row of A

    # ------------------------------------------------------------
    # Main loop over rows i = 0 .. n-1
    #   q[i] = dot(A[i,:], p)
    #   s[:] += A[i,:] * r[i]
    # ------------------------------------------------------------
.Louter:
    test %rsi, %rsi
    jz   .Louter_done

    vbroadcastsd (%r11), %ymm1      # ymm1 = r[i] broadcast to all lanes
    vxorpd %ymm0, %ymm0, %ymm0       # ymm0 = dot-product accumulator

    mov  %r13, %r12                 # r12 = moving A row pointer
    mov  %r9,  %r14                 # r14 = moving p pointer
    mov  %rcx, %r10                 # r10 = moving s pointer
    mov  %rdi, %rax                 # rax = column counter = m

.Linner_vec:
    cmp  $4, %rax
    jb   .Linner_vec_done
    vmovupd (%r12), %ymm2            # A[i, j..j+3]
    vmovupd (%r14), %ymm3            # p[j..j+3]
    vmovupd (%r10), %ymm4            # s[j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm5      # A * p
    vaddpd  %ymm5, %ymm0, %ymm0      # accumulate dot product
    vmulpd  %ymm2, %ymm1, %ymm6      # A * r[i]
    vaddpd  %ymm6, %ymm4, %ymm4      # s += A * r[i]
    vmovupd %ymm4, (%r10)
    add  $32, %r12
    add  $32, %r14
    add  $32, %r10
    sub  $4, %rax
    jmp  .Linner_vec

.Linner_vec_done:
    # Horizontally reduce the 4 lanes of ymm0 into a single scalar
    vextractf128 $1, %ymm0, %xmm7
    vaddpd  %xmm7, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    test %rax, %rax
    jz   .Linner_done

.Linner_scalar:
    vmovsd (%r12), %xmm2
    vmovsd (%r14), %xmm3
    vmovsd (%r10), %xmm4
    vmulsd %xmm2, %xmm3, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    vmulsd %xmm2, %xmm1, %xmm6
    vaddsd %xmm6, %xmm4, %xmm4
    vmovsd %xmm4, (%r10)
    add  $8, %r12
    add  $8, %r14
    add  $8, %r10
    dec  %rax
    jnz  .Linner_scalar

.Linner_done:
    vmovsd %xmm0, (%r8)             # q[i] = dot product
    add  $8, %r8
    add  $8, %r11
    add  %r15, %r13
    dec  %rsi
    jmp  .Louter

.Louter_done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size bicg, .-bicg
