# void trmm(long m, long n, double alpha, const double *A, double *B)
# Computes B = alpha * (A^T * B), where A is unit lower triangular.
#
# Register usage (System V):
#   rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
#
# Internal:
#   rbx = column index j            (callee-saved)
#   r12 = n & -4                    (callee-saved)
#   r9  = row index i
#   r8  = pointer to B row i
#   r11 = k
#   r10 = pointer to B row k
#   rax = pointer to A[k][i]
#   ymm0 = alpha broadcast
#   ymm2 = broadcast of A[k][i]
#   ymm3, ymm4 = temporaries

    .text
    .globl trmm
    .type trmm, @function
trmm:
    push    %rbx
    push    %r12

    vbroadcastsd %xmm0, %ymm0        # ymm0 = alpha in all lanes
    mov     %rsi, %r12
    and     $-4, %r12                # r12 = n - (n mod 4)

    mov     %rcx, %r8                # r8 = B row 0
    lea     (%rdx,%rdi,8), %rax      # rax = A + 8*m  -> &A[1][0]
    xor     %r9d, %r9d               # i = 0

.i_loop:
    # B row i = alpha * (B row i + sum_{k>i} A[k][i] * B row k)
    lea     (%r8,%rsi,8), %r10       # r10 = B row i+1 (first k)
    lea     1(%r9), %r11             # k = i+1
    cmp     %rdi, %r11
    jae     .scale_row               # no k > i: only scale

.k_loop:
    vbroadcastsd (%rax), %ymm2      # ymm2 = A[k][i]
    xor     %ebx, %ebx               # j = 0

.v_loop:
    cmp     %r12, %rbx
    jae     .v_done
    vmovupd (%r8,%rbx,8), %ymm3      # B[i][j..j+3]
    vmovupd (%r10,%rbx,8), %ymm4     # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4      # A[k][i] * B[k][j..]
    vaddpd  %ymm4, %ymm3, %ymm3      # += into B[i][j..]
    vmovupd %ymm3, (%r8,%rbx,8)
    add     $4, %rbx
    jmp     .v_loop
.v_done:
    cmp     %rsi, %rbx               # scalar tail: j in [r12, n)
    jae     .k_next
.s_loop:
    vmovsd  (%r8,%rbx,8), %xmm3
    vmovsd  (%r10,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    inc     %rbx
    cmp     %rsi, %rbx
    jb      .s_loop

.k_next:
    lea     (%rax,%rdi,8), %rax      # rax += 8*m  (next A[k+1][i])
    lea     (%r10,%rsi,8), %r10      # r10 = next B row k
    inc     %r11
    cmp     %rdi, %r11
    jb      .k_loop

.scale_row:
    # scale row i by alpha
    xor     %ebx, %ebx
.scv_loop:
    cmp     %r12, %rbx
    jae     .scv_done
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    add     $4, %rbx
    jmp     .scv_loop
.scv_done:
    cmp     %rsi, %rbx
    jae     .next_row
.scs_loop:
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    inc     %rbx
    cmp     %rsi, %rbx
    jb      .scs_loop

.next_row:
    lea     (%r8,%rsi,8), %r8        # next B row i
    lea     8(%rax,%rdi,8), %rax     # rax += 8*(m+1) -> &A[i+2][i+1]
    inc     %r9
    cmp     %rdi, %r9
    jb      .i_loop

    pop     %r12
    pop     %rbx
    vzeroupper
    ret

    .size trmm, .-trmm
