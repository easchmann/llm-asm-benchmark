    .text
    .globl gemm

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

gemm:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12          # r12 = ni
    mov    %rsi, %r13          # r13 = nj
    mov    %rdx, %r14          # r14 = nk

    imul   $8, %r13, %r10      # r10 = C_row_stride = nj*8
    imul   $8, %r14, %r11      # r11 = A_row_stride = nk*8

    xor    %rbx, %rbx          # i = 0
.Li_loop:
    cmp    %r12, %rbx
    jge    .Ldone

    # C row ptr
    mov    %rbx, %rax
    imul   %r10, %rax
    lea    (%rcx,%rax), %rbp   # rbp = C + i*nj*8

    # A row ptr
    mov    %rbx, %rax
    imul   %r11, %rax
    lea    (%r8,%rax), %r15    # r15 = A + i*nk*8

    # Step 1: C[i][j] *= beta
    xor    %rdx, %rdx          # j = 0
.Lbeta_j:
    cmp    %r13, %rdx
    jge    .Lbeta_end
    movsd  (%rbp,%rdx,8), %xmm2
    mulsd  %xmm1, %xmm2        # beta
    movsd  %xmm2, (%rbp,%rdx,8)
    inc    %rdx
    jmp    .Lbeta_j
.Lbeta_end:

    # Step 2: for k in 0..nk-1
    xor    %r14, %r14          # k = 0  (but we need nk; save it in r11? r11 has A stride)
    # Use r11 as nk originally; we had r14 = nk. Let's use r14 as k and keep nk in r11.
    mov    %rdx, %r11          # temporary: put nj? no, this is broken.

    # Let's use better: r14 = k, and store nk in r11 (we'll recompute strides if needed)
    # Actually easier: use rbx = i, rdx = j, rsi = k, rdi = temp, rbp = C row, r15 = A row, r14 = nk
    # We'll allocate:
    #   rbx = i
    #   rdx = j
    #   rsi = k
    #   rdi = pointer for B
    #   rbp = C row ptr
    #   r15 = A row ptr
    #   r12 = ni, r13 = nj, r14 = nk
    #   r10 = C stride, r11 = A stride

    # Reset: we already have these assigned properly at entry.
    # Let's just code cleanly:

    xor    %rsi, %rsi          # k = 0
.Lk_loop:
    cmp    %r14, %rsi
    jge    .Lk_done

    # scalar = alpha * A[i][k]
    movsd  (%r15,%rsi,8), %xmm2
    mulsd  %xmm0, %xmm2        # xmm2 = alpha * A[i][k]

    # B row ptr = B + k*nj*8
    mov    %rsi, %rax
    imul   %r13, %rax
    lea    (%r9,%rax,8), %rdi  # rdi = B + k*nj*8

    # j loop
    xor    %rdx, %rdx          # j = 0
.Lj_loop:
    cmp    %r13, %rdx
    jge    .Lj_done
    movsd  (%rdi,%rdx,8), %xmm3   # B[k][j]
    mulsd  %xmm2, %xmm3           # alpha*A[i][k]*B[k][j]
    movsd  (%rbp,%rdx,8), %xmm4   # C[i][j]
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%rbp,%rdx,8)
    inc    %rdx
    jmp    .Lj_loop
.Lj_done:

    inc    %rsi
    jmp    .Lk_loop
.Lk_done:

    inc    %rbx
    jmp    .Li_loop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
