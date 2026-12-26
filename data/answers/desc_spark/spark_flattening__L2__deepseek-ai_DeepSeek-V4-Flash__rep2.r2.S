.text
.globl spark_flattening
spark_flattening:
    // rdi = n, rsi = q, rdx = flat
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp

    mov %rdi, %r14
    cmp $0, %r14
    jle .Lend

    mov %rsi, %r15
    mov %rdx, %r13

    // constants
    movsd .Lc_eta(%rip), %xmm15
    movsd .Lc_085(%rip), %xmm14
    movsd .Lc_075(%rip), %xmm13
    movsd .Lc_010(%rip), %xmm12
    movsd .Lc_050(%rip), %xmm11
    movsd .Lc1(%rip), %xmm10
    xorpd %xmm9, %xmm9

    xor %r12, %r12

.Lloop:
    // For j = i-1
    lea -1(%r12), %rbx
    // compute cell addresses
    // j-2 = index j+1, j-1 = j+2, j = j+3, j+1 = j+4, j+2 = j+5

    lea 1(%rbx), %r8
    imul $56, %r8, %r8
    add %r15, %r8          // r8 = &p_{j-2} (cell base address)

    lea 2(%rbx), %rcx
    imul $56, %rcx, %rcx
    add %r15, %rcx         // rcx = &p_{j-1} (cell base)

    lea 3(%rbx), %rax
    imul $56, %rax, %rax
    add %r15, %rax         // rax = &p_j (cell base)

    lea 4(%rbx), %rdx
    imul $56, %rdx, %rdx
    add %r15, %rdx         // rdx = &p_{j+1} (cell base)

    lea 5(%rbx), %r9
    imul $56, %r9, %r9
    add %r15, %r9          // r9 = &p_{j+2} (cell base)

    // Load pressures (offset 32 within cell)
    movsd 32(%rax), %xmm0    // p_j
    movsd 32(%rcx), %xmm1    // p_{j-1}
    movsd 32(%rdx), %xmm2    // p_{j+1}
    movsd 32(%r8), %xmm3     // p_{j-2}
    movsd 32(%r9), %xmm4     // p_{j+2}

    subsd %xmm1, %xmm2
    andpd .Labs_mask(%rip), %xmm2    // Δp
    movsd %xmm2, %xmm5

    subsd %xmm3, %xmm4
    andpd .Labs_mask(%rip), %xmm4
    maxsd %xmm15, %xmm4
    divsd %xmm4, %xmm5     // b

    movsd 40(%rax), %xmm6  // γ_j
    mulsd %xmm0, %xmm6
    divsd %xmm6, %xmm2     // Z

    movsd %xmm14, %xmm7
    subsd %xmm5, %xmm7
    divsd %xmm12, %xmm7
    maxsd %xmm9, %xmm7
    minsd %xmm10, %xmm7    // a

    movsd 8(%rcx), %xmm6   // u_{j-1}
    movsd 8(%rdx), %xmm8   // u_{j+1}
    ucomisd %xmm6, %xmm8
    jae .Lf_one_im1

    movsd %xmm13, %xmm8
    subsd %xmm2, %xmm8
    divsd %xmm11, %xmm8
    minsd %xmm10, %xmm8
    maxsd %xmm7, %xmm8
    movsd %xmm8, 0(%rsp)
    jmp .Lf_done_im1

.Lf_one_im1:
    movsd %xmm10, 0(%rsp)

.Lf_done_im1:

    // For j = i
    mov %r12, %rbx

    lea 1(%rbx), %r8
    imul $56, %r8, %r8
    add %r15, %r8

    lea 2(%rbx), %rcx
    imul $56, %rcx, %rcx
    add %r15, %rcx

    lea 3(%rbx), %rax
    imul $56, %rax, %rax
    add %r15, %rax

    lea 4(%rbx), %rdx
    imul $56, %rdx, %rdx
    add %r15, %rdx

    lea 5(%rbx), %r9
    imul $56, %r9, %r9
    add %r15, %r9

    movsd 32(%rax), %xmm0
    movsd 32(%rcx), %xmm1
    movsd 32(%rdx), %xmm2
    movsd 32(%r8), %xmm3
    movsd 32(%r9), %xmm4

    subsd %xmm1, %xmm2
    andpd .Labs_mask(%rip), %xmm2
    movsd %xmm2, %xmm5

    subsd %xmm3, %xmm4
    andpd .Labs_mask(%rip), %xmm4
    maxsd %xmm15, %xmm4
    divsd %xmm4, %xmm5

    movsd 40(%rax), %xmm6
    mulsd %xmm0, %xmm6
    divsd %xmm6, %xmm2

    movsd %xmm14, %xmm7
    subsd %xmm5, %xmm7
    divsd %xmm12, %xmm7
    maxsd %xmm9, %xmm7
    minsd %xmm10, %xmm7

    movsd 8(%rcx), %xmm6
    movsd 8(%rdx), %xmm8
    ucomisd %xmm6, %xmm8
    jae .Lf_one_i

    movsd %xmm13, %xmm8
    subsd %xmm2, %xmm8
    divsd %xmm11, %xmm8
    minsd %xmm10, %xmm8
    maxsd %xmm7, %xmm8
    movsd %xmm8, 8(%rsp)
    jmp .Lf_done_i

.Lf_one_i:
    movsd %xmm10, 8(%rsp)

.Lf_done_i:

    // For j = i+1
    lea 1(%r12), %rbx

    lea 1(%rbx), %r8
    imul $56, %r8, %r8
    add %r15, %r8

    lea 2(%rbx), %rcx
    imul $56, %rcx, %rcx
    add %r15, %rcx

    lea 3(%rbx), %rax
    imul $56, %rax, %rax
    add %r15, %rax

    lea 4(%rbx), %rdx
    imul $56, %rdx, %rdx
    add %r15, %rdx

    lea 5(%rbx), %r9
    imul $56, %r9, %r9
    add %r15, %r9

    movsd 32(%rax), %xmm0
    movsd 32(%rcx), %xmm1
    movsd 32(%rdx), %xmm2
    movsd 32(%r8), %xmm3
    movsd 32(%r9), %xmm4

    subsd %xmm1, %xmm2
    andpd .Labs_mask(%rip), %xmm2
    movsd %xmm2, %xmm5

    subsd %xmm3, %xmm4
    andpd .Labs_mask(%rip), %xmm4
    maxsd %xmm15, %xmm4
    divsd %xmm4, %xmm5

    movsd 40(%rax), %xmm6
    mulsd %xmm0, %xmm6
    divsd %xmm6, %xmm2

    movsd %xmm14, %xmm7
    subsd %xmm5, %xmm7
    divsd %xmm12, %xmm7
    maxsd %xmm9, %xmm7
    minsd %xmm10, %xmm7

    movsd 8(%rcx), %xmm6
    movsd 8(%rdx), %xmm8
    ucomisd %xmm6, %xmm8
    jae .Lf_one_ip1

    movsd %xmm13, %xmm8
    subsd %xmm2, %xmm8
    divsd %xmm11, %xmm8
    minsd %xmm10, %xmm8
    maxsd %xmm7, %xmm8
    movsd %xmm8, 16(%rsp)
    jmp .Lf_done_ip1

.Lf_one_ip1:
    movsd %xmm10, 16(%rsp)

.Lf_done_ip1:

    // min of f_{i-1}, f_i, f_{i+1}
    movsd 16(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd 0(%rsp), %xmm1
    minsd %xmm1, %xmm0

    movsd %xmm0, (%r13,%r12,8)

    inc %r12
    cmp %r14, %r12
    jl .Lloop

.Lend:
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.section .rodata
.align 16
.Labs_mask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lc_eta:    .double 1e-99
.Lc_085:    .double 0.85
.Lc_075:    .double 0.75
.Lc_010:    .double 0.10
.Lc_050:    .double 0.50
.Lc1:       .double 1.0
