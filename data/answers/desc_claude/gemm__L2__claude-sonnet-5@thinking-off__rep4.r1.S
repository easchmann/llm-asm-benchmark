.text
.globl gemm
.type gemm,@function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#            double *C, const double *A, const double *B)
#
# Args (SysV):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B

gemm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save sizes / pointers
    mov     %rdi, %r10      # ni (loop bound for i, stays constant)
    mov     %rsi, %r11      # nj
    mov     %rdx, %r12      # nk
    mov     %rcx, %r13      # C
    mov     %r8,  %r14      # A
    mov     %r9,  %r15      # B

    # Save alpha/beta
    movsd   %xmm0, %xmm8    # alpha
    movsd   %xmm1, %xmm9    # beta

    vbroadcastsd %xmm9, %ymm9   # beta broadcast (for scaling)

    xorpd   %xmm10, %xmm10  # zero register for beta==0 check
    ucomisd %xmm10, %xmm9
    sete    %bl              # bl = 1 if beta == 0.0
    movzbq  %bl, %rbp        # rbp = 0/1 flag for beta==0 (temporary use)

    #------------------------------------------------------------
    # Step 1: scale C by beta (or zero it if beta == 0)
    #------------------------------------------------------------
    mov     %r10, %rax      # rax = ni (row counter)
    mov     %r13, %rcx      # rcx = pointer to current C row

scale_row_loop:
    test    %rax, %rax
    jz      scale_done
    mov     %r11, %r9       # j counter
    mov     %rcx, %r8       # pointer within row

    cmp     $1, %rbp
    je      scale_zero_row

scale_col_loop_vec:
    cmp     $4, %r9
    jl      scale_col_loop_scalar
    vmovupd (%r8), %ymm0
    vmulpd  %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    add     $32, %r8
    sub     $4, %r9
    jmp     scale_col_loop_vec

scale_col_loop_scalar:
    test    %r9, %r9
    jz      scale_row_next
    movsd   (%r8), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, (%r8)
    add     $8, %r8
    dec     %r9
    jmp     scale_col_loop_scalar

scale_zero_row:
    vxorpd  %ymm0, %ymm0, %ymm0
scale_zero_vec:
    cmp     $4, %r9
    jl      scale_zero_scalar
    vmovupd %ymm0, (%r8)
    add     $32, %r8
    sub     $4, %r9
    jmp     scale_zero_vec
scale_zero_scalar:
    test    %r9, %r9
    jz      scale_row_next
    movsd   %xmm0, (%r8)
    add     $8, %r8
    dec     %r9
    jmp     scale_zero_scalar

scale_row_next:
    mov     %r11, %rdx
    shl     $3, %rdx
    add     %rdx, %rcx
    dec     %rax
    jmp     scale_row_loop

scale_done:

    #------------------------------------------------------------
    # Step 2: C += alpha * A * B
    #
    # for i in 0..ni:
    #   for k in 0..nk:
    #     a = alpha * A[i*nk + k]
    #     Crow = C + i*nj
    #     Brow = B + k*nj
    #     for j in 0..nj: Crow[j] += a * Brow[j]   (vectorized)
    #------------------------------------------------------------

    mov     $0, %rbp          # i = 0  (rbp no longer needed for beta flag)

i_loop:
    cmp     %r10, %rbp
    jge     i_loop_done

    # Crow = C + i*nj*8
    mov     %rbp, %rax
    imul    %r11, %rax
    lea     (%r13,%rax,8), %r9     # r9 = Crow pointer (base for this i)

    # Arow_base = A + i*nk*8
    mov     %rbp, %rax
    imul    %r12, %rax
    lea     (%r14,%rax,8), %rbx    # rbx = pointer to A[i*nk + k], advances with k

    mov     $0, %rcx           # k = 0
k_loop:
    cmp     %r12, %rcx
    jge     k_loop_done

    movsd   (%rbx), %xmm0
    mulsd   %xmm8, %xmm0        # a = alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm0   # broadcast a into ymm0

    # Brow = B + k*nj*8
    mov     %rcx, %rax
    imul    %r11, %rax
    lea     (%r15,%rax,8), %rdx   # rdx = Brow pointer

    mov     %r9, %r8            # r8 = Crow working pointer
    mov     %r11, %rsi          # j counter = nj

j_loop_vec:
    cmp     $4, %rsi
    jl      j_loop_scalar
    vmovupd (%r8), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vmovupd %ymm1, (%r8)
    add     $32, %r8
    add     $32, %rdx
    sub     $4, %rsi
    jmp     j_loop_vec

j_loop_scalar:
    test    %rsi, %rsi
    jz      k_loop_next
    movsd   (%r8), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r8)
    add     $8, %r8
    add     $8, %rdx
    dec     %rsi
    jmp     j_loop_scalar

k_loop_next:
    add     $8, %rbx
    inc     %rcx
    jmp     k_loop

k_loop_done:
    inc     %rbp
    jmp     i_loop

i_loop_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    vzeroupper
    ret

.size gemm, .-gemm
