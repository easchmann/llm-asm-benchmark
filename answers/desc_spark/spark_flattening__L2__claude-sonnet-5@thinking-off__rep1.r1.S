# void spark_flattening(long n, const double *q, double *flat)
#
# q[7*(i+3)+v] gives value v (0=density,1=u(x-vel),2=v,3=w,4=pressure,
# 5=gamma,6=internal energy) for cell i, i in [-3, n+2].
#
# flat[i] = min(f_{i-1}, f_i, f_{i+1}) for i in [0, n-1]
# f_j is computed from cells j-2..j+2, so f_j is needed for j in [-1, n].
#
# Strategy: compute f_j for j = -1..n into a stack buffer of n+2 doubles
# (f_buf[k] = f_{k-1}), then compute flat[i] as the min of three
# consecutive buffer entries.

.section .rodata
.align 16
abs_mask:       .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.align 8
eta_const:      .double 1e-99
c085:           .double 0.85
c075:           .double 0.75
cden1:          .double 0.1     # 0.85 - 0.75
cden2:          .double 0.5     # 0.75 - 0.25
one_const:      .double 1.0
zero_const:     .double 0.0

.text
.globl spark_flattening
.type spark_flattening,@function
spark_flattening:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12          # r12 = n
    mov  %rsi, %r13          # r13 = q base pointer
    mov  %rdx, %r14          # r14 = flat pointer

    # allocate f buffer: n+2 doubles, f_buf[k] = f_{k-1}, k = 0..n+1
    lea  2(%r12), %r15       # r15 = n+2  (buffer element count)
    mov  %r15, %rax
    shl  $3, %rax             # bytes = (n+2)*8
    add  $31, %rax
    and  $-16, %rax
    sub  %rax, %rsp
    mov  %rsp, %rbx           # rbx = f buffer base

    movapd abs_mask(%rip), %xmm9

    xor  %rcx, %rcx           # k = 0 .. n+1 ; j = k-1
.Lf_loop:
    cmp  %r15, %rcx
    jge  .Lf_done

    mov  %rcx, %rax
    sub  $1, %rax               # rax = j   (j = k - 1)

    # compute byte offset bases for cells j-2, j-1, j, j+1, j+2
    # cell index (j+2) corresponds to q element index (j+2)+3 = j+5
    mov  %rax, %r8
    add  $1, %r8                # (j-2)+3 = j+1
    imul $56, %r8
    add  %r13, %r8               # r8 -> cell (j-2)

    mov  %rax, %r9
    add  $2, %r9                 # (j-1)+3 = j+2
    imul $56, %r9
    add  %r13, %r9                # r9 -> cell (j-1)

    mov  %rax, %r10
    add  $3, %r10                  # j+3
    imul $56, %r10
    add  %r13, %r10                 # r10 -> cell j

    mov  %rax, %r11
    add  $4, %r11                   # (j+1)+3 = j+4
    imul $56, %r11
    add  %r13, %r11                  # r11 -> cell (j+1)

    mov  %rax, %rdx
    add  $5, %rdx                     # (j+2)+3 = j+5
    imul $56, %rdx
    add  %r13, %rdx                    # rdx -> cell (j+2)

    movsd 32(%r8), %xmm0        # p_{j-2}
    movsd 32(%rdx), %xmm2        # p_{j+2}
    movsd 32(%r9), %xmm3         # p_{j-1}
    movsd 32(%r11), %xmm4        # p_{j+1}
    movsd 32(%r10), %xmm5        # p_j
    movsd 40(%r10), %xmm6        # gamma_j
    movsd 8(%r9), %xmm7          # u_{j-1}
    movsd 8(%r11), %xmm8         # u_{j+1}

    # Delta p_j = |p_{j+1} - p_{j-1}|
    movapd %xmm4, %xmm10
    subsd  %xmm3, %xmm10
    andpd  %xmm9, %xmm10          # xmm10 = Delta p_j

    # denom2 = max(eta, |p_{j+2} - p_{j-2}|)
    movapd %xmm2, %xmm11
    subsd  %xmm0, %xmm11
    andpd  %xmm9, %xmm11
    movsd  eta_const(%rip), %xmm12
    maxsd  %xmm12, %xmm11          # xmm11 = denom2

    # b_j = Delta p_j / denom2
    movapd %xmm10, %xmm13
    divsd  %xmm11, %xmm13           # xmm13 = b_j

    # Z_j = Delta p_j / (gamma_j * p_j)
    mulsd  %xmm5, %xmm6             # xmm6 = gamma_j * p_j
    movapd %xmm10, %xmm14
    divsd  %xmm6, %xmm14             # xmm14 = Z_j

    # a_j = max(0, min(1, (0.85 - b_j)/0.10))
    movsd  c085(%rip), %xmm0
    subsd  %xmm13, %xmm0
    movsd  cden1(%rip), %xmm1
    divsd  %xmm1, %xmm0
    movsd  one_const(%rip), %xmm2
    minsd  %xmm2, %xmm0
    movsd  zero_const(%rip), %xmm3
    maxsd  %xmm3, %xmm0               # xmm0 = a_j

    # candidate = max(a_j, min(1, (0.75 - Z_j)/0.50))
    movsd  c075(%rip), %xmm4
    subsd  %xmm14, %xmm4
    movsd  cden2(%rip), %xmm5
    divsd  %xmm5, %xmm4
    movsd  one_const(%rip), %xmm6
    minsd  %xmm6, %xmm4
    maxsd  %xmm0, %xmm4                 # xmm4 = candidate f

    movsd  one_const(%rip), %xmm1       # default f = 1.0
    comisd %xmm7, %xmm8                 # compare u_{j+1} (xmm8) vs u_{j-1} (xmm7)
    jae    .Lf_store                     # if u_{j+1} >= u_{j-1}, keep f = 1
    movsd  %xmm4, %xmm1                  # else f = candidate
.Lf_store:
    movsd  %xmm1, (%rbx,%rcx,8)

    inc  %rcx
    jmp  .Lf_loop
.Lf_done:

    # flat[i] = min(f_buf[i], f_buf[i+1], f_buf[i+2])
    # since f_buf[k] = f_{k-1}: buf[i]=f_{i-1}, buf[i+1]=f_i, buf[i+2]=f_{i+1}
    xor  %rcx, %rcx
.Lflat_loop:
    cmp  %r12, %rcx
    jge  .Lflat_done

    movsd 0(%rbx,%rcx,8), %xmm0
    movsd 8(%rbx,%rcx,8), %xmm1
    movsd 16(%rbx,%rcx,8), %xmm2
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    movsd %xmm0, (%r14,%rcx,8)

    inc  %rcx
    jmp  .Lflat_loop
.Lflat_done:

    mov  %rbp, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
.size spark_flattening, .-spark_flattening
