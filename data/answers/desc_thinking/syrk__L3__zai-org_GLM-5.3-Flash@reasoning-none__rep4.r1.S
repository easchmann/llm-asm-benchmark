/* call-id: 653189 */
/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * For 0 <= j <= i < n (lower triangle of C incl. diagonal):
 *     C[i][j] = beta*C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k]
 * Entries with j > i are left unchanged.  C (n x n) and A (n x m) are
 * row-major.  The k-loop is vectorized with AVX: 8 doubles per iteration
 * (two ymm loads, two accumulators).  The vector loop is properly guarded
 * and only runs for full 8-element chunks (floor(m/8) of them), followed
 * by a scalar tail for the remaining (m & 7) elements, so all memory
 * accesses stay within the current A rows for every m.  No calls.
 *
 * System V AMD64:  n=%rdi  m=%rsi  alpha=%xmm0  beta=%xmm1  C=%rdx  A=%rcx
 */
        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        endbr64
        push    %rbx                    # callee-saved regs used below
        push    %rbp
        push    %r12
        push    %r13
        sub     $8, %rsp

        vmovapd %xmm0, %xmm15           # xmm15 = alpha
        vmovapd %xmm1, %xmm14           # xmm14 = beta

        mov     %rdx, %r8               # r8 = start of C row i
        mov     %rcx, %r9               # r9 = start of A row i
        xor     %r12, %r12              # i = 0
        jmp     .Lsyrk_chk

.Lsyrk_row:
        mov     %r8, %r13               # r13 = &C[i][0]
        mov     %rcx, %r11              # r11 = &A[j][0], j starts at 0
        lea     1(%r12), %r10           # inner loop count = i + 1  (j = 0..i)

.Lsyrk_col:
        # ---- dot = sum_k A[i][k] * A[j][k] ----
        mov     %rsi, %rbx
        shr     $3, %rbx                # number of full 8-element chunks
        mov     %rsi, %rbp
        and     $7, %rbp                # scalar remainder (m % 8)
        xor     %eax, %eax              # byte offset of element k in a row
        vxorpd  %ymm0, %ymm0, %ymm0     # acc0 = 0
        vxorpd  %ymm1, %ymm1, %ymm1     # acc1 = 0
        test    %rbx, %rbx              # guard: enter vector loop only if > 0
        je      .Lsyrk_sct
.Lsyrk_vec:
        vmovupd (%r9,%rax), %ymm2       # A[i][k..k+3]
        vmovupd (%r11,%rax), %ymm3      # A[j][k..k+3]
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r9,%rax), %ymm2     # A[i][k+4..k+7]
        vmovupd 32(%r11,%rax), %ymm3    # A[j][k+4..k+7]
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        add     $64, %rax
        dec     %rbx
        jne     .Lsyrk_vec

.Lsyrk_sct:                             # scalar tail (m % 8 elements)
        test    %rbp, %rbp
        je      .Lsyrk_dot
.Lsyrk_scl:
        vmovsd  (%r9,%rax), %xmm2
        vmovsd  (%r11,%rax), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        add     $8, %rax
        dec     %rbp
        jne     .Lsyrk_scl

.Lsyrk_dot:                             # horizontal reduction -> dot in xmm0
        vaddpd        %ymm0, %ymm1, %ymm1   # combine the two accumulators
        vextractf128  $1, %ymm1, %xmm0
        vaddpd        %xmm0, %xmm1, %xmm1   # 4 lanes -> 2 lanes
        vhaddpd       %xmm1, %xmm1, %xmm0   # 2 lanes -> 1 (low qword = dot)

        # C[i][j] = beta*C[i][j] + alpha*dot
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  (%r13), %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13)

        add     $8, %r13                # next C element (&C[i][j+1])
        lea     (%r11,%rsi,8), %r11     # &A[j+1][0]
        dec     %r10
        jne     .Lsyrk_col

        lea     (%r8,%rdi,8), %r8       # next C row start
        lea     (%r9,%rsi,8), %r9       # next A row start
        inc     %r12
.Lsyrk_chk:
        cmp     %rdi, %r12
        jb      .Lsyrk_row

        vzeroupper
        add     $8, %rsp
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
