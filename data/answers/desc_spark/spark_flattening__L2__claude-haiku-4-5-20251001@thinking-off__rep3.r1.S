.globl spark_flattening
.text

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp
    
    test    %rdi, %rdi
    jle     .Lexit
    
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    xor     %r15, %r15
    
    movsd   .Leta(%rip), %xmm7
    
.Lloop_i:
    cmp     %r15, %r12
    jle     .Lexit
    
    # Compute f_{i-1}
    mov     %r15, %rax
    sub     $1, %rax
    call    .Lcompute_f_j
    movsd   %xmm0, %xmm4
    
    # Compute f_i
    mov     %r15, %rax
    call    .Lcompute_f_j
    movsd   %xmm0, %xmm5
    
    # Compute f_{i+1}
    mov     %r15, %rax
    add     $1, %rax
    call    .Lcompute_f_j
    movsd   %xmm0, %xmm6
    
    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    minsd   %xmm5, %xmm4
    minsd   %xmm6, %xmm4
    
    movsd   %xmm4, (%r14, %r15, 8)
    
    inc     %r15
    jmp     .Lloop_i
    
.Lcompute_f_j:
    # Input: rax = j
    # Output: xmm0 = f_j
    push    %rbx
    push    %rcx
    
    # Base offset for cell j: 7*(j+3)*8 = 56*j + 168
    mov     %rax, %rbx
    add     $3, %rbx
    imul    $56, %rbx
    
    # Get p_j, gamma_j, u_j
    movsd   32(%r13, %rbx), %xmm0    # p_j
    movsd   40(%r13, %rbx), %xmm1    # gamma_j
    movsd   8(%r13, %rbx), %xmm2     # u_j
    
    # Get p_{j-1}, u_{j-1}
    mov     %rax, %rcx
    sub     $1, %rcx
    add     $3, %rcx
    imul    $56, %rcx
    movsd   32(%r13, %rcx), %xmm3    # p_{j-1}
    movsd   8(%r13, %rcx), %xmm9     # u_{j-1}
    
    # Get p_{j+1}, u_{j+1}
    mov     %rax, %rcx
    add     $1, %rcx
    add     $3, %rcx
    imul    $56, %rcx
    movsd   32(%r13, %rcx), %xmm10   # p_{j+1}
    movsd   8(%r13, %rcx), %xmm11    # u_{j+1}
    
    # Get p_{j-2}
    mov     %rax, %rcx
    sub     $2, %rcx
    add     $3, %rcx
    imul    $56, %rcx
    movsd   32(%r13, %rcx), %xmm12   # p_{j-2}
    
    # Get p_{j+2}
    mov     %rax, %rcx
    add     $2, %rcx
    add     $3, %rcx
    imul    $56, %rcx
    movsd   32(%r13, %rcx), %xmm13   # p_{j+2}
    
    # Delta p_j = |p_{j+1} - p_{j-1}|
    movsd   %xmm10, %xmm14
    subsd   %xmm3, %xmm14
    andpd   .Lsign_mask(%rip), %xmm14
    
    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    movsd   %xmm13, %xmm15
    subsd   %xmm12, %xmm15
    andpd   .Lsign_mask(%rip), %xmm15
    maxsd   %xmm7, %xmm15
    movsd   %xmm14, %xmm8
    divsd   %xmm15, %xmm8
    
    # Z_j = Delta p_j / (gamma_j * p_j)
    movsd   %xmm1, %xmm15
    mulsd   %xmm0, %xmm15
    movsd   %xmm14, %xmm3
    divsd   %xmm15, %xmm3
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd   .Lpoint85(%rip), %xmm4
    subsd   %xmm8, %xmm4
    movsd   .Lpoint1(%rip), %xmm5
    divsd   %xmm5, %xmm4
    movsd   .Lone(%rip), %xmm5
    minsd   %xmm5, %xmm4
    movsd   .Lzero(%rip), %xmm5
    maxsd   %xmm5, %xmm4
    
    # Check if u_{j+1} < u_{j-1}
    comisd  %xmm9, %xmm11
    jae     .Lf_j_else
    
    # if u_{j+1} < u_{j-1}:
    # f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd   .Lpoint75(%rip), %xmm5
    subsd   %xmm3, %xmm5
    movsd   .Lpoint5(%rip), %xmm6
    divsd   %xmm6, %xmm5
    movsd   .Lone(%rip), %xmm6
    minsd   %xmm6, %xmm5
    maxsd   %xmm4, %xmm5
    movsd   %xmm5, %xmm0
    jmp     .Lend_compute_f_j
    
.Lf_j_else:
    movsd   .Lone(%rip), %xmm0
    
.Lend_compute_f_j:
    pop     %rcx
    pop     %rbx
    ret

.Lexit:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.section .rodata
.align 8
.Leta:
    .double 1e-99
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Lpoint1:
    .double 0.1
.Lpoint5:
    .double 0.5
.Lpoint75:
    .double 0.75
.Lpoint85:
    .double 0.85
.Lsign_mask:
    .quad 0x7fffffffffffffff
