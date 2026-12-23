    .text
    .globl gemm
    .type  gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B
#
# Register use:
#   ymm13 = broadcast alpha      ymm14 = broadcast beta
#   rbx   = current C row ptr    r14   = current A row ptr
#   r10   = i                    r11   = j (or scale index)
#   r12   = k                    r15   = current B row (k) ptr
#   rax   = temporary / vector-loop limit

gemm:
    push    %rbx
    push    %r12
    push    %r14
    push    %r15

    vbroadcastsd %xmm0, %ymm13          # alpha
    vbroadcastsd %xmm1, %ymm14          # beta

    mov     %rcx, %rbx                  # C row pointer
    mov     %r8,  %r14                  # A row pointer
    xor     %r10, %r10                  # i = 0

    test    %rdi, %rdi
    jle     .Ldone

.Liloop:
    # ---- C[i, :] *= beta ----
    mov     %rsi, %rax
    and     $-4, %rax                   # vector limit = nj & ~3
    xor     %r11, %r11                  # j = 0

.Lscale_v:
    cmp     %rax, %r11
    jge     .Lscale_s
    vmovupd (%rbx,%r11,8), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%r11,8)
    add     $4, %r11
    jmp     .Lscale_v

.Lscale_s:
    cmp     %rsi, %r11
    jge     .Lscale_done
    vmovsd  (%rbx,%r11,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r11,8)
    inc     %r11
    jmp     .Lscale_s

.Lscale_done:
    # ---- for k: C[i, :] += (alpha*A[i,k]) * B[k, :] ----
    xor     %r12, %r12                  # k = 0

.Lk_loop:
    cmp     %rdx, %r12
    jge     .Lk_done

    # t = alpha * A[i,k], broadcast into ymm2
    vmovsd  (%r14,%r12,8), %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # r15 = B + k*nj
    mov     %r12, %rax
    imul    %rsi, %rax
    lea     (%r9,%rax,8), %r15

    # inner j loop, vector part
    mov     %rsi, %rax
    and     $-4, %rax
    xor     %r11, %r11

.Lj_v:
    cmp     %rax, %r11
    jge     .Lj_s
    vmovupd (%r15,%r11,8), %ymm0        # B[k, j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm0         # t * B
    vmovupd (%rbx,%r11,8), %ymm1        # C[i, j..j+3]
    vaddpd  %ymm0, %ymm1, %ymm1         # C + t*B
    vmovupd %ymm1, (%rbx,%r11,8)
    add     $4, %r11
    jmp     .Lj_v

    # inner j loop, scalar tail
.Lj_s:
    cmp     %rsi, %r11
    jge     .Lj_done
    vmovsd  (%r15,%r11,8), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%rbx,%r11,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx,%r11,8)
    inc     %r11
    jmp     .Lj_s

.Lj_done:
    inc     %r12
    jmp     .Lk_loop

.Lk_done:
    # advance row pointers
    lea     (%r14,%rdx,8), %r14         # A += nk
    lea     (%rbx,%rsi,8), %rbx         # C += nj

    inc     %r10
    cmp     %rdi, %r10
    jl      .Liloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r12
    pop     %rbx
    ret

    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
