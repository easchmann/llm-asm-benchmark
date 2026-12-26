.text
.globl trmm
.type trmm, @function
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    push %rbx
    push %r13

    vbroadcastsd %xmm0, %ymm15      # ymm15 = alpha broadcast to 4 lanes

    xorq %r8, %r8                   # i = 0

.Louter:
    cmpq %rdi, %r8
    jge .Louter_done

    movq %r8, %rax
    imulq %rsi, %rax                 # rax = i*n
    leaq (%rcx,%rax,8), %r10          # r10 = &B[i*n]  (row_i pointer)

    leaq 1(%r8), %r9                  # k = i+1

.Linner_k:
    cmpq %rdi, %r9
    jge .Lk_done

    movq %r9, %rax
    imulq %rdi, %rax                  # rax = k*m
    addq %r8, %rax                    # rax = k*m + i
    vmovsd (%rdx,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1         # ymm1 = A[k][i] broadcast to 4 lanes

    movq %r9, %rax
    imulq %rsi, %rax                  # rax = k*n
    leaq (%rcx,%rax,8), %r11          # r11 = &B[k*n] (row_k pointer)

    xorq %rbx, %rbx                   # j = 0
    movq %rsi, %r13
    andq $-4, %r13                    # r13 = n rounded down to multiple of 4

.Lj_vec:
    cmpq %r13, %rbx
    jge .Lj_vec_done
    vmovupd (%r10,%rbx,8), %ymm2
    vmovupd (%r11,%rbx,8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rbx,8)
    addq $4, %rbx
    jmp .Lj_vec

.Lj_vec_done:
.Lj_scalar:
    cmpq %rsi, %rbx
    jge .Lj_scalar_done
    vmovsd (%r11,%rbx,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd (%r10,%rbx,8), %xmm2
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r10,%rbx,8)
    incq %rbx
    jmp .Lj_scalar

.Lj_scalar_done:
    incq %r9
    jmp .Linner_k

.Lk_done:
    xorq %rbx, %rbx
    movq %rsi, %r13
    andq $-4, %r13

.Lscale_vec:
    cmpq %r13, %rbx
    jge .Lscale_vec_done
    vmovupd (%r10,%rbx,8), %ymm2
    vmulpd %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rbx,8)
    addq $4, %rbx
    jmp .Lscale_vec

.Lscale_vec_done:
.Lscale_scalar:
    cmpq %rsi, %rbx
    jge .Lscale_scalar_done
    vmovsd (%r10,%rbx,8), %xmm2
    vmulsd %xmm15, %xmm2, %xmm2
    vmovsd %xmm2, (%r10,%rbx,8)
    incq %rbx
    jmp .Lscale_scalar

.Lscale_scalar_done:
    incq %r8
    jmp .Louter

.Louter_done:
    pop %r13
    pop %rbx
    ret

.size trmm, .-trmm
