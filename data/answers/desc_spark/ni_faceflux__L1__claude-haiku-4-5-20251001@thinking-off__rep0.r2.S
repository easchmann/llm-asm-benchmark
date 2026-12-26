.global ni_faceflux
.section .rodata
.align 8
const_1e99:  .double 1e-99
const_1e36:  .double 1e-36
const_085:   .double 0.85
const_010:   .double 0.10
const_075:   .double 0.75
const_050:   .double 0.50
const_1_0:   .double 1.0
const_0_0:   .double 0.0
const_2_0:   .double 2.0
const_neg1:  .double -1.0
const_neg2:  .double -2.0
const_neg4:  .double -4.0
const_neg7:  .double -7.0
const_3_0:   .double 3.0
const_5_0:   .double 5.0
const_6_0:   .double 6.0
const_11_0:  .double 11.0
const_025:   .double 0.25
const_13_12: .double 1.08333333333333
const_06:    .double 0.6
const_03:    .double 0.3
const_01:    .double 0.1

.text
ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $0x8000, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %r8, %r15
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    mov %rcx, -40(%rbp)
    
    mov $-1, %rbx
.flat_loop:
    cmp %r12, %rbx
    jg .flat_done
    
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax
    
    movsd 40(%r13,%rax), %xmm4
    
    mov %rbx, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm5
    
    mov %rbx, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm6
    
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm7
    
    mov %rbx, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm8
    
    mov %rbx, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    movsd 32(%r13,%rax), %xmm9
    
    mov %rbx, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm10
    
    mov %rbx, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13,%rax), %xmm11
    
    movsd %xmm8, %xmm12
    subsd %xmm6, %xmm12
    movsd %xmm12, %xmm13
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm13
    jae .d1_pos
    negsd %xmm12
.d1_pos:
    movsd %xmm12, %xmm5
    
    movsd %xmm9, %xmm12
    subsd 0(%rbp), %xmm12
    movsd %xmm12, %xmm13
    xorpd %xmm14, %xmm14
    comisd %xmm14, %xmm13
    jae .d2_pos
    negsd %xmm12
.d2_pos:
    movsd %xmm12, %xmm6
    
    lea const_1e99(%rip), %rax
    movsd (%rax), %xmm12
    maxsd %xmm6, %xmm12
    movsd %xmm5, %xmm13
    divsd %xmm12, %xmm13
    
    movsd %xmm7, %xmm12
    mulsd %xmm4, %xmm12
    movsd %xmm5, %xmm14
    divsd %xmm12, %xmm14
    
    lea const_085(%rip), %rax
    movsd (%rax), %xmm12
    subsd %xmm13, %xmm12
    lea const_010(%rip), %rax
    movsd (%rax), %xmm13
    divsd %xmm13, %xmm12
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm13
    minsd %xmm13, %xmm12
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm13
    maxsd %xmm13, %xmm12
    
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm13
    
    comisd %xmm10, %xmm11
    jae .no_shock
    
    lea const_075(%rip), %rax
    movsd (%rax), %xmm13
    subsd %xmm14, %xmm13
    lea const_050(%rip), %rax
    movsd (%rax), %xmm15
    divsd %xmm15, %xmm13
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm15
    minsd %xmm15, %xmm13
    maxsd %xmm12, %xmm13
    
.no_shock:
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm15
    minsd %xmm15, %xmm13
    
    mov %rbx, %rax
    add $1, %rax
    imul $8, %rax
    sub $0x1000, %rax
    movsd %xmm13, (%rbp,%rax)
    
    inc %rbx
    jmp .flat_loop
    
.flat_done:
    mov $-1, %rbx
    
.face_loop:
    cmp %r12, %rbx
    jg .face_done
    
    xor %r9, %r9
    
.var_loop:
    cmp $7, %r9
    jge .next_face
    
    mov $-2, %r10
.get_s:
    cmp $3, %r10
    jge .s_ready
    
    mov %rbx, %rax
    add %r10, %rax
    add $3, %rax
    imul $56, %rax
    mov %r9, %rcx
    imul $8, %rcx
    movsd (%r13,%rax,%rcx), %xmm0
    
    mov %r10, %rax
    add $2, %rax
    imul $8, %rax
    sub $0x0800, %rax
    movsd %xmm0, (%rbp,%rax)
    
    inc %r10
    jmp .get_s
    
.s_ready:
    sub $0x0800, %r10
    movsd 0(%rbp,%r10,8), %xmm0
    mov $1, %rax
    imul $8, %rax
    movsd (%rbp,%rax,%r10,1), %xmm1
    mov $2, %rax
    imul $8, %rax
    movsd (%rbp,%rax,%r10,1), %xmm2
    mov $3, %rax
    imul $8, %rax
    movsd (%rbp,%rax,%r10,1), %xmm3
    mov $4, %rax
    imul $8, %rax
    movsd (%rbp,%rax,%r10,1), %xmm4
    
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_neg7(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_11_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    sub $0x0A00, %rax
    movsd %xmm6, (%rbp,%rax)
    
    lea const_neg1(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_5_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    sub $0x0A08, %rax
    movsd %xmm6, (%rbp,%rax)
    
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_5_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    subsd %xmm4, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    sub $0x0A10, %rax
    movsd %xmm6, (%rbp,%rax)
    
    lea const_neg1(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_5_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    sub $0x0A18, %rax
    movsd %xmm6, (%rbp,%rax)
    
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_5_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    subsd %xmm3, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    sub $0x0A20, %rax
    movsd %xmm6, (%rbp,%rax)
    
    lea const_11_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm5, %xmm6
    
    lea const_neg7(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_2_0(%rip), %rax
    movsd (%rax), %xmm5
    movsd %xmm4, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm6
    
    lea const_6_0(%rip), %rax
    movsd (%rax), %xmm5
    divsd %xmm5, %xmm6
    sub $0x0A28, %rax
    movsd %xmm6, (%rbp,%rax)
    
    movsd %xmm0, %xmm5
    lea const_neg2(%rip), %rax
    movsd (%rax), %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm0, %xmm7
    lea const_neg4(%rip), %rax
    movsd (%rax), %xmm8
    movsd %xmm1, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    
    lea const_3_0(%rip), %rax
    movsd (%rax), %xmm8
    movsd %xmm2, %xmm9
    mulsd %xmm8, %xmm9
    addsd %xmm9, %xmm7
    
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    
    lea const_025(%rip), %rax
    movsd (%rax), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6
    sub $0x0A30, %rax
    movsd %xmm6, (%rbp,%rax)
    
    movsd %xmm1, %xmm5
    lea const_neg2(%rip), %rax
    movsd (%rax), %xmm6
    movsd %xmm2, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm7
    mulsd %xmm7, %xmm6
    
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    movsd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    
    lea const_025(%rip), %rax
    movsd (%rax), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6
    sub $0x0A38, %rax
    movsd %xmm6, (%rbp,%rax)
    
    movsd %xmm2, %xmm5
    lea const_neg2(%rip), %rax
    movsd (%rax), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    
    lea const_13_12(%rip), %rax
    movsd (%rax), %xmm7
    mulsd %xmm7, %xmm6
    
    lea const_3_0(%rip), %rax
    movsd (%rax), %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    
    lea const_neg4(%rip), %rax
    movsd (%rax), %xmm7
    movsd %xmm3, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    
    movsd %xmm8, %xmm9
    mulsd %xmm9, %xmm9
    
    lea const_025(%rip), %rax
    movsd (%rax), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm9, %xmm6
    sub $0x0A40, %rax
    movsd %xmm6, (%rbp,%rax)
    
    sub $0x0A30, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0A40, %rax
    movsd (%rbp,%rax), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm6
    jae .tau_pos
    negsd %xmm5
.tau_pos:
    sub $0x0A48, %rax
    movsd %xmm5, (%rbp,%rax)
    
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm5
    
    sub $0x0A30, %rax
    movsd (%rbp,%rax), %xmm6
    addsd %xmm5, %xmm6
    sub $0x0A48, %rax
    movsd (%rbp,%rax), %xmm7
    divsd %xmm6, %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm6
    addsd %xmm7, %xmm6
    sub $0x0A50, %rax
    movsd %xmm6, (%rbp,%rax)
    
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm5
    sub $0x0A38, %rax
    movsd (%rbp,%rax), %xmm6
    addsd %xmm5, %xmm6
    sub $0x0A48, %rax
    movsd (%rbp,%rax), %xmm7
    divsd %xmm6, %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm6
    addsd %xmm7, %xmm6
    sub $0x0A58, %rax
    movsd %xmm6, (%rbp,%rax)
    
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm5
    sub $0x0A40, %rax
    movsd (%rbp,%rax), %xmm6
    addsd %xmm5, %xmm6
    sub $0x0A48, %rax
    movsd (%rbp,%rax), %xmm7
    divsd %xmm6, %xmm7
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm6
    addsd %xmm7, %xmm6
    sub $0x0A60, %rax
    movsd %xmm6, (%rbp,%rax)
    
    lea const_01(%rip), %rax
    movsd (%rax), %xmm5
    sub $0x0A50, %rax
    movsd (%rbp,%rax), %xmm6
    mulsd %xmm6, %xmm5
    sub $0x0A68, %rax
    movsd %xmm5, (%rbp,%rax)
    
    lea const_06(%rip), %rax
    movsd (%rax), %xmm5
    sub $0x0A58, %rax
    movsd (%rbp,%rax), %xmm6
    mulsd %xmm6, %xmm5
    sub $0x0A70, %rax
    movsd %xmm5, (%rbp,%rax)
    
    lea const_03(%rip), %rax
    movsd (%rax), %xmm5
    sub $0x0A60, %rax
    movsd (%rbp,%rax), %xmm6
    mulsd %xmm6, %xmm5
    sub $0x0A78, %rax
    movsd %xmm5, (%rbp,%rax)
    
    sub $0x0A68, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0A70, %rax
    movsd (%rbp,%rax), %xmm6
    addsd %xmm6, %xmm5
    sub $0x0A78, %rax
    movsd (%rbp,%rax), %xmm6
    addsd %xmm6, %xmm5
    sub $0x0A80, %rax
    movsd %xmm5, (%rbp,%rax)
    
    sub $0x0A68, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0A80, %rax
    divsd (%rbp,%rax), %xmm5
    sub $0x0A68, %rax
    movsd %xmm5, (%rbp,%rax)
    
    sub $0x0A70, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0A80, %rax
    divsd (%rbp,%rax), %xmm5
    sub $0x0A70, %rax
    movsd %xmm5, (%rbp,%rax)
    
    sub $0x0A78, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0A80, %rax
    divsd (%rbp,%rax), %xmm5
    sub $0x0A78, %rax
    movsd %xmm5, (%rbp,%rax)
    
    sub $0x0A68, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0A00, %rax
    movsd (%rbp,%rax), %xmm6
    mulsd %xmm6, %xmm5
    
    sub $0x0A70, %rax
    movsd (%rbp,%rax), %xmm6
    sub $0x0A08, %rax
    movsd (%rbp,%rax), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    sub $0x0A78, %rax
    movsd (%rbp,%rax), %xmm6
    sub $0x0A10, %rax
    movsd (%rbp,%rax), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    sub $0x0A88, %rax
    movsd %xmm5, (%rbp,%rax)
    
    lea const_03(%rip), %rax
    movsd (%rax), %xmm5
    sub $0x0A50, %rax
    movsd (%rbp,%rax), %xmm6
    mulsd %xmm6, %xmm5
    sub $0x0A90, %rax
    movsd %xmm5, (%rbp,%rax)
    
    lea const_06(%rip), %rax
    movsd (%rax), %xmm5
    sub $0x0A58, %rax
    movsd (%rbp,%rax), %xmm6
    mulsd %xmm6, %xmm5
    sub $0x0A98, %rax
    movsd %xmm5, (%rbp,%rax)
    
    lea const_01(%rip), %rax
    movsd (%rax), %xmm5
    sub $0x0A60, %rax
    movsd (%rbp,%rax), %xmm6
    mulsd %xmm6, %xmm5
    sub $0x0AA0, %rax
    movsd %xmm5, (%rbp,%rax)
    
    sub $0x0A90, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0A98, %rax
    movsd (%rbp,%rax), %xmm6
    addsd %xmm6, %xmm5
    sub $0x0AA0, %rax
    movsd (%rbp,%rax), %xmm6
    addsd %xmm6, %xmm5
    sub $0x0AA8, %rax
    movsd %xmm5, (%rbp,%rax)
    
    sub $0x0A90, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0AA8, %rax
    divsd (%rbp,%rax), %xmm5
    sub $0x0A90, %rax
    movsd %xmm5, (%rbp,%rax)
    
    sub $0x0A98, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0AA8, %rax
    divsd (%rbp,%rax), %xmm5
    sub $0x0A98, %rax
    movsd %xmm5, (%rbp,%rax)
    
    sub $0x0AA0, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0AA8, %rax
    divsd (%rbp,%rax), %xmm5
    sub $0x0AA0, %rax
    movsd %xmm5, (%rbp,%rax)
    
    sub $0x0A90, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0A18, %rax
    movsd (%rbp,%rax), %xmm6
    mulsd %xmm6, %xmm5
    
    sub $0x0A98, %rax
    movsd (%rbp,%rax), %xmm6
    sub $0x0A20, %rax
    movsd (%rbp,%rax), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    
    sub $0x0AA0, %rax
    movsd (%rbp,%rax), %xmm6
    sub $0x0A28, %rax
    movsd (%rbp,%rax), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    sub $0x0AB0, %rax
    movsd %xmm5, (%rbp,%rax)
    
    mov %rbx, %rax
    add $1, %rax
    imul $8, %rax
    sub $0x1000, %rax
    movsd (%rbp,%rax), %xmm5
    
    sub $0x0AE8, %rax
    movsd (%rbp,%rax), %xmm6
    sub $0x0AB0, %rax
    movsd (%rbp,%rax), %xmm7
    
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm9
    movsd %xmm5, %xmm10
    subsd %xmm10, %xmm9
    
    mulsd %xmm5, %xmm7
    sub $0x0AE8, %rax
    movsd (%rbp,%rax), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm7
    sub $0x0AB0, %rax
    movsd %xmm7, (%rbp,%rax)
    
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm7
    sub $0x0A88, %rax
    movsd (%rbp,%rax), %xmm8
    lea const_1_0(%rip), %rax
    movsd (%rax), %xmm9
    movsd %xmm5, %xmm10
    subsd %xmm10, %xmm9
    mulsd %xmm5, %xmm8
    sub $0x0AE8, %rax
    movsd (%rbp,%rax), %xmm10
    mulsd %xmm9, %xmm10
    addsd %xmm10, %xmm8
    sub $0x0A88, %rax
    movsd %xmm8, (%rbp,%rax)
    
    sub $0x0A88, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0AE8, %rax
    movsd (%rbp,%rax), %xmm6
    subsd %xmm6, %xmm5
    
    sub $0x0AE8, %rax
    movsd (%rbp,%rax), %xmm6
    sub $0x0AB0, %rax
    movsd (%rbp,%rax), %xmm7
    subsd %xmm7, %xmm6
    
    mulsd %xmm6, %xmm5
    
    lea const_0_0(%rip), %rax
    movsd (%rax), %xmm6
    comisd %xmm6, %xmm5
    ja .no_monotone
    
    sub $0x0AE8, %rax
    movsd (%rbp,%rax), %xmm5
    sub $0x0AB0, %rax
    movsd %xmm5, (%rbp,%rax)
    sub $0x0A88, %rax
    movsd %xmm5, (%rbp,%rax)
    
.no_monotone:
    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax
    add %r9, %rax
    imul $8, %rax
    sub $0x4000, %rax
    sub $0x0AB0, %rax
    movsd (%rbp), %xmm5
    movsd %xmm5, (%rbp,%rax)
    
    mov %rbx, %rax
    imul $56, %rax
    add %r9, %rax
    imul $8, %rax
    sub $0x4000, %rax
    sub $0x0A88, %rax
    movsd (%rbp), %xmm5
    movsd %xmm5, (%rbp,%rax)
    
    inc %r9
    jmp .var_loop
    
.next_face:
    inc %rbx
    jmp .face_loop
    
.face_done:
    xor %rbx, %rbx
.flux_loop:
    cmp %r12, %rbx
    jg .flux_done
    
    mov %rbx, %rax
    imul $40, %rax
    
    lea const_0_0(%rip), %rcx
    movsd (%rcx), %xmm14
    
    movsd %xmm14, (%r15,%rax)
    movsd %xmm14, 8(%r15,%rax)
    movsd %xmm14, 16(%r15,%rax)
    movsd %xmm14, 24(%r15,%rax)
    movsd %xmm14, 32(%r15,%rax)
    
    inc %rbx
    jmp .flux_loop
    
.flux_done:
    add $0x80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
