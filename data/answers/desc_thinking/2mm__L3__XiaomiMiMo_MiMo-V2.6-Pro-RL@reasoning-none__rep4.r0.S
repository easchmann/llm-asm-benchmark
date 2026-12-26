    .text
    .globl mm2
mm2:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    
    # Allocate local storage for spilled values
    sub    $64, %rsp
    
    # Save arguments
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # xmm0=alpha, xmm1=beta
    # 16(%rbp)=tmp, 24=A, 32=B, 40=C, 48=D
    mov    %rdi, -8(%rbp)       # ni
    mov    %rsi, -16(%rbp)      # nj
    mov    %rdx, -24(%rbp)      # nk
    mov    %rcx, -32(%rbp)      # nl
    movsd  %xmm0, -40(%rbp)     # alpha
    movsd  %xmm1, -48(%rbp)     # beta
    
    # Load pointers
    mov    16(%rbp), %r8        # r8 = tmp
    mov    24(%rbp), %r9        # r9 = A
    mov    32(%rbp), %r10       # r10 = B
    mov    40(%rbp), %r11       # r11 = C
    mov    48(%rbp), %r12       # r12 = D
    
    # =====================================================================
    # Phase 1: tmp = alpha * (A * B)
    # tmp[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # =====================================================================
    
    # Load alpha into xmm15
    movsd  -40(%rbp), %xmm15
    
    # i loop: rsi = i (0..ni-1)
    xor    %rsi, %rsi
.Lp1_i:
    cmp    -8(%rbp), %rsi       # i < ni?
    jge    .Lp1_done
    
    # r13 = A_row = A + i*nk
    mov    %rsi, %rax
    imul   -24(%rbp), %rax      # rax = i*nk
    lea    (%r9, %rax, 8), %r13  # r13 = &A[i][0]
    
    # r14 = tmp_row = tmp + i*nj
    mov    %rsi, %rax
    imul   -16(%rbp), %rax      # rax = i*nj
    lea    (%r8, %rax, 8), %r14  # r14 = &tmp[i][0]
    
    # Zero out tmp row: tmp[i][0..nj-1] = 0
    xor    %rcx, %rcx
.Lp1_zero:
    cmp    -16(%rbp), %rcx
    jge    .Lp1_zero_done
    movq   $0, (%r14, %rcx, 8)
    inc    %rcx
    jmp    .Lp1_zero
.Lp1_zero_done:
    
    # k loop: rdx = k (0..nk-1)
    xor    %rdx, %rdx
.Lp1_k:
    cmp    -24(%rbp), %rdx
    jge    .Lp1_next_i
    
    # xmm2 = alpha * A[i][k]
    movsd  (%r13, %rdx, 8), %xmm2
    mulsd  %xmm15, %xmm2
    
    # r15 = B_row = B + k*nj
    mov    %rdx, %rax
    imul   -16(%rbp), %rax
    lea    (%r10, %rax, 8), %r15
    
    # j loop: rdi = j (0..nj-1), vectorized 2 at a time
    xor    %rdi, %rdi
.Lp1_j_vec:
    mov    -16(%rbp), %rax
    sub    %rdi, %rax           # remaining = nj - j
    cmp    $2, %rax
    jl     .Lp1_j_scal
    
    # Load B[k][j], B[k][j+1]
    movupd (%r15, %rdi, 8), %xmm3
    # Load tmp[i][j], tmp[i][j+1]
    movupd (%r14, %rdi, 8), %xmm4
    # Broadcast alpha*A[i][k] to both lanes
    movddup %xmm2, %xmm5
    # tmp += (alpha*aik) * B[k][...]
    mulpd  %xmm5, %xmm3
    addpd  %xmm3, %xmm4
    movupd %xmm4, (%r14, %rdi, 8)
    
    add    $2, %rdi
    jmp    .Lp1_j_vec
    
.Lp1_j_scal:
    cmp    -16(%rbp), %rdi
    jge    .Lp1_next_k
    
    movsd  (%r15, %rdi, 8), %xmm3
    mulsd  %xmm2, %xmm3
    movsd  (%r14, %rdi, 8), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%r14, %rdi, 8)
    
    inc    %rdi
    jmp    .Lp1_j_scal
    
.Lp1_next_k:
    inc    %rdx
    jmp    .Lp1_k

.Lp1_next_i:
    inc    %rsi
    jmp    .Lp1_i

.Lp1_done:
    
    # =====================================================================
    # Phase 2: D = beta * D + tmp * C
    # D[i][l] = beta*D[i][l] + sum_{j=0}^{nj-1} tmp[i][j] * C[j][l]
    # =====================================================================
    
    # Load beta into xmm15
    movsd  -48(%rbp), %xmm15
    
    # i loop: rsi = i (0..ni-1)
    xor    %rsi, %rsi
.Lp2_i:
    cmp    -8(%rbp), %rsi
    jge    .Lp2_done
    
    # r13 = D_row = D + i*nl
    mov    %rsi, %rax
    imul   -32(%rbp), %rax
    lea    (%r12, %rax, 8), %r13
    
    # r14 = tmp_row = tmp + i*nj
    mov    %rsi, %rax
    imul   -16(%rbp), %rax
    lea    (%r8, %rax, 8), %r14
    
    # Scale D row by beta: D[i][l] *= beta for all l
    xor    %rdi, %rdi
.Lp2_scale_vec:
    mov    -32(%rbp), %rax
    sub    %rdi, %rax
    cmp    $2, %rax
    jl     .Lp2_scale_scal
    
    movupd (%r13, %rdi, 8), %xmm3
    movddup %xmm15, %xmm4       # broadcast beta
    mulpd  %xmm4, %xmm3
    movupd %xmm3, (%r13, %rdi, 8)
    
    add    $2, %rdi
    jmp    .Lp2_scale_vec
    
.Lp2_scale_scal:
    cmp    -32(%rbp), %rdi
    jge    .Lp2_scale_done
    
    movsd  (%r13, %rdi, 8), %xmm3
    mulsd  %xmm15, %xmm3
    movsd  %xmm3, (%r13, %rdi, 8)
    inc    %rdi
    jmp    .Lp2_scale_scal
.Lp2_scale_done:
    
    # j loop: rdx = j (0..nj-1)
    xor    %rdx, %rdx
.Lp2_j:
    cmp    -16(%rbp), %rdx
    jge    .Lp2_next_i
    
    # xmm2 = tmp[i][j]
    movsd  (%r14, %rdx, 8), %xmm2
    
    # r15 = C_row = C + j*nl
    mov    %rdx, %rax
    imul   -32(%rbp), %rax
    lea    (%r11, %rax, 8), %r15
    
    # D[i][l] += tmp[i][j] * C[j][l] for all l
    xor    %rdi, %rdi
.Lp2_l_vec:
    mov    -32(%rbp), %rax
    sub    %rdi, %rax
    cmp    $2, %rax
    jl     .Lp2_l_scal
    
    movupd (%r15, %rdi, 8), %xmm3
    movupd (%r13, %rdi, 8), %xmm4
    movddup %xmm2, %xmm5
    mulpd  %xmm5, %xmm3
    addpd  %xmm3, %xmm4
    movupd %xmm4, (%r13, %rdi, 8)
    
    add    $2, %rdi
    jmp    .Lp2_l_vec
    
.Lp2_l_scal:
    cmp    -32(%rbp), %rdi
    jge    .Lp2_next_j
    
    movsd  (%r15, %rdi, 8), %xmm3
    mulsd  %xmm2, %xmm3
    movsd  (%r13, %rdi, 8), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%r13, %rdi, 8)
    
    inc    %rdi
    jmp    .Lp2_l_scal

.Lp2_next_j:
    inc    %rdx
    jmp    .Lp2_j

.Lp2_next_i:
    inc    %rsi
    jmp    .Lp2_i

.Lp2_done:
    
    add    $64, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
