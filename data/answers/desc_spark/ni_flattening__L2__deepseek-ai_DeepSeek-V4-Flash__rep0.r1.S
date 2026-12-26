    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # rdi = n
    # rsi = q
    # rdx = flat

    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp

    mov    %rdi, %r12          # n
    mov    %rsi, %r13          # q
    mov    %rdx, %r14          # flat

    # Check if n == 0 (shouldn't happen but guard)
    test   %r12, %r12
    jz     .Ldone

    # Preload constants
    movsd  .Leta(%rip), %xmm15      # 1e-99
    movsd  .Lone(%rip), %xmm14      # 1.0
    movsd  .Lzero(%rip), %xmm13     # 0.0
    movsd  .Lp85(%rip), %xmm12      # 0.85
    movsd  .Lp75(%rip), %xmm11      # 0.75
    movsd  .Lp25(%rip), %xmm10      # 0.25
    movsd  .Ldenom1(%rip), %xmm9    # 0.85 - 0.75 = 0.10
    movsd  .Ldenom2(%rip), %xmm8    # 0.75 - 0.25 = 0.50

    xor    %r15, %r15              # i = 0

.Lloop:
    # Compute indices
    # q base pointer: q[7*(i+2)+v] => offset = 7*(i+2)*8 = 56*(i+2)
    mov    %r15, %rax
    add    $2, %rax                # i+2
    imul   $56, %rax, %rax         # byte offset for cell i+2 (which is cell i in q)

    # Load p_{i}  = q[7*(i)+0] i.e offset = rax + 0*8 = rax
    movsd  (%r13,%rax), %xmm0      # p_i
    # Load p_{i+1} => offset += 56
    movsd  56(%r13,%rax), %xmm1    # p_{i+1}
    # Load p_{i-1} => offset -= 56
    movsd  -56(%r13,%rax), %xmm2   # p_{i-1}
    # Load p_{i+2} => offset += 112
    movsd  112(%r13,%rax), %xmm3   # p_{i+2}
    # Load p_{i-2} => offset -= 112
    movsd  -112(%r13,%rax), %xmm4  # p_{i-2}

    # Delta p_i = |p_{i+1} - p_{i-1}|
    subsd  %xmm2, %xmm1            # p1 - p_prev
    andpd  .Labsmask(%rip), %xmm1  # |..|
    movapd %xmm1, %xmm0            # save delta_p in xmm0 (needed later)
    
    # b_i = delta_p / max(eta, |p_{i+2} - p_{i-2}|)
    movsd  %xmm3, %xmm5
    subsd  %xmm4, %xmm5            # p_{i+2} - p_{i-2}
    andpd  .Labsmask(%rip), %xmm5  # abs
    maxsd  %xmm15, %xmm5           # max(eta, abs)
    movapd %xmm0, %xmm6
    divsd  %xmm5, %xmm6            # delta_p / denom  => b_i
    # xmm6 = b_i

    # Z_i = delta_p / (gamma_i * p_i)
    # load gamma_i: offset rax + 5*8 = rax+40
    movsd  40(%r13,%rax), %xmm5    # gamma_i
    mulsd  %xmm0, %xmm5            # gamma_i * p_i (note p_i currently in xmm0)
    movapd %xmm0, %xmm7            # copy delta_p
    divsd  %xmm5, %xmm7            # Z_i
    # xmm7 = Z_i

    # a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    movapd %xmm12, %xmm5           # 0.85
    subsd  %xmm6, %xmm5            # 0.85 - b_i
    divsd  %xmm9, %xmm5            # /0.10
    maxsd  %xmm13, %xmm5           # max(0, ...)
    minsd  %xmm14, %xmm5           # min(1, ...)
    movapd %xmm5, %xmm6            # a_i in xmm6

    # f_i = max(a_i, min(1, (0.75 - Z_i) / 0.50))
    movapd %xmm11, %xmm5           # 0.75
    subsd  %xmm7, %xmm5            # 0.75 - Z_i
    divsd  %xmm8, %xmm5            # /0.50
    maxsd  %xmm13, %xmm5
    minsd  %xmm14, %xmm5           # min(1, ...)
    maxsd  %xmm6, %xmm5            # f = max(a_i, second)
    movapd %xmm5, %xmm6            # f if u_{i+1} < u_i

    # Check u_{i+1} < u_i
    movsd  (%r13,%rax), %xmm5      # u_i at offset+8 (x-velocity)
    # load u_{i+1}: offset+56+8
    movsd  56(%r13,%rax), %xmm4    # u_{i+1}
    comisd %xmm5, %xmm4            # compare u_{i+1}, u_i
    jae    .Lskip                 # if u_{i+1} >= u_i, then f=1

    # u_{i+1} < u_i: use f from xmm6
    movsd  %xmm6, (%r14,%r15,8)
    jmp    .Lnext

.Lskip:
    movsd  %xmm14, (%r14,%r15,8)   # store 1.0

.Lnext:
    inc    %r15
    cmp    %r12, %r15
    jl     .Lloop

.Ldone:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .section .rodata
.Leta:
    .double 1e-99
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Lp85:
    .double 0.85
.Lp75:
    .double 0.75
.Lp25:
    .double 0.25
.Ldenom1:
    .double 0.10
.Ldenom2:
    .double 0.50
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .text
.Lfunc_end:
    .size ni_flattening, .Lfunc_end - ni_flattening
