# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
.globl syrk
.text
syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # Save args into registers not clobbered
    mov     %rdi, %r8          # n
    mov     %rsi, %r9          # m
    mov     %rdx, %r10         # C
    mov     %rcx, %r11         # A

    # Broadcast alpha, beta into xmm registers we keep around
    vmovsd  %xmm0, %xmm2, %xmm2   # dummy to avoid warnings (not needed)
    vmovapd %xmm0, %xmm14         # alpha scalar
    vmovapd %xmm1, %xmm15         # beta scalar
    vmovddup %xmm14, %xmm14       # alpha in both lanes (for xmm use)
    vmovddup %xmm15, %xmm15       # beta in both lanes

    # broadcast to ymm for vector mult
    vbroadcastsd %xmm0, %ymm12    # alpha broadcast (ymm12)
    vbroadcastsd %xmm1, %ymm13    # beta broadcast (ymm13)

    xor     %r12, %r12            # i = 0

.i_loop:
    cmp     %r8, %r12
    jge     .done

    # ---- Phase 1: C[i*n + j] *= beta, for j = 0..i ----
    mov     %r12, %rax
    imul    %r8, %rax             # rax = i*n
    lea     (%r10,%rax,8), %r13    # r13 = &C[i*n]

    lea     1(%r12), %rbx          # count = i+1
    xor     %rcx, %rcx             # j = 0

    # vectorized by 4 doubles using ymm13 (beta)
.beta_vec_loop:
    mov     %rbx, %rax
    sub     %rcx, %rax
    cmp     $4, %rax
    jl      .beta_scalar_loop
    vmovupd (%r13,%rcx,8), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rcx,8)
    add     $4, %rcx
    jmp     .beta_vec_loop

.beta_scalar_loop:
    cmp     %rbx, %rcx
    jge     .phase1_done
    vmovsd  (%r13,%rcx,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rcx,8)
    inc     %rcx
    jmp     .beta_scalar_loop

.phase1_done:

    # ---- Phase 2: for k in 0..m: for j in 0..i: C[i*n+j] += alpha*A[i*m+k]*A[j*m+k] ----
    mov     %r12, %rax
    imul    %r9, %rax              # rax = i*m
    lea     (%r11,%rax,8), %r14    # r14 = &A[i*m]

    xor     %r15, %r15             # k = 0

.k_loop:
    cmp     %r9, %r15
    jge     .i_next

    # load A[i*m+k], scalar
    vmovsd  (%r14,%r15,8), %xmm0
    # alpha * A[i*m+k]
    vmulsd  %xmm14, %xmm0, %xmm0
    # broadcast scaled value to ymm for vector loop
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm1   # ymm1 = scaled value broadcast (4 copies)

    # we need A[j*m + k] for j=0..i, which is strided by m (not contiguous)
    # so vectorize via gather manually (no hardware gather simpler: just do scalar loads but still vectorize multiply/add by loading 4 at a time with manual offsets)

    mov     %rbx, %rbp             # rbp = i+1 (count), reuse as loop bound
    xor     %rcx, %rcx             # j = 0

.j_vec_loop:
    mov     %rbp, %rax
    sub     %rcx, %rax
    cmp     $4, %rax
    jl      .j_scalar_loop

    # Load A[(j+0)*m+k], A[(j+1)*m+k], A[(j+2)*m+k], A[(j+3)*m+k] into ymm2
    mov     %rcx, %rax
    imul    %r9, %rax
    add     %r15, %rax
    lea     (%r11,%rax,8), %rdx    # &A[j*m+k]

    vmovsd  (%rdx), %xmm2
    vmovsd  (%rdx,%r9,8), %xmm3
    lea     (%r9,%r9), %rax
    vmovsd  (%rdx,%rax,8), %xmm4
    lea     (%rax,%r9), %rax
    vmovsd  (%rdx,%rax,8), %xmm5

    vunpcklpd %xmm3, %xmm2, %xmm2   # xmm2 = [A_j0, A_j1]
    vunpcklpd %xmm5, %xmm4, %xmm4   # xmm4 = [A_j2, A_j3]
    vinsertf128 $1, %xmm4, %ymm2, %ymm2   # ymm2 = [A_j0,A_j1,A_j2,A_j3]

    # multiply by scaled value (ymm1) -> ymm6
    vmulpd  %ymm1, %ymm2, %ymm6

    # load C[i*n+j..j+3], add, store
    vmovupd (%r13,%rcx,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rcx,8)

    add     $4, %rcx
    jmp     .j_vec_loop

.j_scalar_loop:
    cmp     %rbp, %rcx
    jge     .k_next

    mov     %rcx, %rax
    imul    %r9, %rax
    add     %r15, %rax
    vmovsd  (%r11,%rax,8), %xmm2     # A[j*m+k]
    vmulsd  %xmm0, %xmm2, %xmm2      # xmm0 low = alpha*A[i*m+k]; use low lane
    vmovsd  (%r13,%rcx,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rcx,8)
    inc     %rcx
    jmp     .j_scalar_loop

.k_next:
    inc     %r15
    jmp     .k_loop

.i_next:
    inc     %r12
    jmp     .i_loop

.done:
    vzeroupper
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
