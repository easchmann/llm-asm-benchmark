# gemm: C = C*beta + alpha * A*B  (row-major matrices)
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B

    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r15        # r15 = ni (outer loop counter, counts down)
    mov  %rsi, %r14        # r14 = nj (temp)
    mov  %rdx, %r13        # r13 = nk (k loop bound)

    mov  %r14, %r12
    shl  $3, %r12            # r12 = nj*8  (row stride in bytes, for C and B)

    mov  %r14, %r11
    and  $-4, %r11            # r11 = vec_count = largest multiple of 4 <= nj
    mov  %r14, %r10
    sub  %r11, %r10            # r10 = remainder = nj - vec_count (0..3)

    vbroadcastsd %xmm0, %ymm2   # ymm2 = alpha in all lanes
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta  in all lanes

    test %r15, %r15
    jle  .Lgemm_done

.Lgemm_outer_i:
    # ---- C[i, :] *= beta ----
    xor  %rax, %rax
    test %r11, %r11
    je   .Lgemm_scale_scalar
    mov  %r11, %rdi
    shl  $3, %rdi
.Lgemm_scale_vec:
    vmovupd (%rcx,%rax), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax)
    add  $32, %rax
    cmp  %rdi, %rax
    jb   .Lgemm_scale_vec
.Lgemm_scale_scalar:
    mov  %r10, %rdi
    test %rdi, %rdi
    jz   .Lgemm_scale_done
.Lgemm_scale_scalar_loop:
    vmovsd (%rcx,%rax), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rax)
    add  $8, %rax
    dec  %rdi
    jnz  .Lgemm_scale_scalar_loop
.Lgemm_scale_done:

    # ---- accumulate over k:  C[i,:] += alpha*A[i,k]*B[k,:] ----
    mov  %r9, %rbx           # rbx = B row pointer, reset to B base
    xor  %rdx, %rdx           # rdx = k counter

    test %r13, %r13
    jle  .Lgemm_k_done

.Lgemm_k_loop:
    vmovsd (%r8), %xmm4
    add  $8, %r8
    vmulsd %xmm2, %xmm4, %xmm4       # xmm4 = alpha * A[i,k]
    vbroadcastsd %xmm4, %ymm5        # ymm5 = av in all lanes

    xor  %rax, %rax
    test %r11, %r11
    je   .Lgemm_k_scalar
    mov  %r11, %rdi
    shl  $3, %rdi
.Lgemm_k_vec:
    vmovupd (%rbx,%rax), %ymm0
    vmovupd (%rcx,%rax), %ymm1
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax)
    add  $32, %rax
    cmp  %rdi, %rax
    jb   .Lgemm_k_vec
.Lgemm_k_scalar:
    mov  %r10, %rdi
    test %rdi, %rdi
    jz   .Lgemm_k_scalar_done
.Lgemm_k_scalar_loop:
    vmovsd (%rbx,%rax), %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vmovsd (%rcx,%rax), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rax)
    add  $8, %rax
    dec  %rdi
    jnz  .Lgemm_k_scalar_loop
.Lgemm_k_scalar_done:

    add  %r12, %rbx
    inc  %rdx
    cmp  %r13, %rdx
    jl   .Lgemm_k_loop

.Lgemm_k_done:
    add  %r12, %rcx
    dec  %r15
    jnz  .Lgemm_outer_i

.Lgemm_done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size gemm, .-gemm
