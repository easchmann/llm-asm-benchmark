# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# SysV AMD64 calling convention:
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B
#
# Computation performed (same operation order as the reference loops,
# just with the k and j loops swapped, which does not change the
# order of additions applied to any individual accumulator):
#
#   for i in 0..m-1:
#       for k in i+1..m-1:
#           a = A[k*m+i]
#           for j in 0..n-1:
#               B[i*n+j] += a * B[k*n+j]
#       for j in 0..n-1:
#           B[i*n+j] = alpha * B[i*n+j]

    .text
    .globl trmm
    .type trmm, @function

trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # broadcast alpha to all 4 lanes of ymm15 (kept for whole function)
    vbroadcastsd %xmm0, %ymm15

    # r12 = n*8  (B row stride in bytes)
    mov %rsi, %r12
    shl $3, %r12

    # r13 = m*8  (A row stride in bytes)
    mov %rdi, %r13
    shl $3, %r13

    # r10 = rowi = B  (address of row i of B, starts at row 0)
    mov %rcx, %r10

    # r15 = aStart = A + m*8  (address of A[(i+1)*m + i] for i = 0)
    lea (%rdx,%r13,1), %r15

    # r8 = iCount = m  (outer loop trip count)
    mov %rdi, %r8

    # r9 = kcount = m-1  (number of k-iterations for current i)
    mov %rdi, %r9
    dec %r9

.Louter_loop:
    test %r8, %r8
    jz .Louter_done

    # inner loop setup
    mov %r9, %r14               # r14 = kc = trip count for this i
    lea (%r10,%r12,1), %r11     # r11 = rowk = rowi + n*8  (B row i+1)
    mov %r15, %rcx              # rcx = aCol = aStart

.Lk_loop:
    test %r14, %r14
    jz .Lk_done

    vbroadcastsd (%rcx), %ymm14      # a_ki broadcast to all lanes

    # vectorized: rowi[j] += a_ki * rowk[j]  for j = 0..n-1
    xor %rdx, %rdx
.Lacc_vec:
    lea 4(%rdx), %rax
    cmp %rsi, %rax
    jg .Lacc_rem
    vmovupd (%r11,%rdx,8), %ymm1
    vmulpd %ymm14, %ymm1, %ymm1
    vmovupd (%r10,%rdx,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rdx,8)
    add $4, %rdx
    jmp .Lacc_vec
.Lacc_rem:
    cmp %rsi, %rdx
    jge .Lacc_done
    vmovsd (%r11,%rdx,8), %xmm1
    vmulsd %xmm14, %xmm1, %xmm1
    vmovsd (%r10,%rdx,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rdx,8)
    inc %rdx
    jmp .Lacc_rem
.Lacc_done:

    add %r13, %rcx       # aCol += m*8
    add %r12, %r11       # rowk += n*8
    dec %r14
    jmp .Lk_loop

.Lk_done:
    # scale rowi by alpha: rowi[j] = alpha * rowi[j]  for j = 0..n-1
    xor %rdx, %rdx
.Lscale_vec:
    lea 4(%rdx), %rax
    cmp %rsi, %rax
    jg .Lscale_rem
    vmovupd (%r10,%rdx,8), %ymm1
    vmulpd %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rdx,8)
    add $4, %rdx
    jmp .Lscale_vec
.Lscale_rem:
    cmp %rsi, %rdx
    jge .Lscale_done
    vmovsd (%r10,%rdx,8), %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rdx,8)
    inc %rdx
    jmp .Lscale_rem
.Lscale_done:

    # advance to next i
    add %r12, %r10          # rowi += n*8
    lea 8(%r13), %rax       # rax = m*8 + 8
    add %rax, %r15          # aStart += m*8 + 8
    dec %r9                 # kcount -= 1 for next iteration
    dec %r8                 # iCount -= 1
    jmp .Louter_loop

.Louter_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size trmm, .-trmm
