.globl spark_riemann
spark_riemann:
    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $576, %rsp
    
    movsd %xmm0, (%rsp)
    mov 16(%rbp), %r9
    mov %r9, 8(%rsp)
    
    xor %r10, %r10
    
.loop_f:
    cmp %rdi, %r10
    jg .done_loop
    
    mov %r10, %rax
    imul $56, %rax
    lea (%rdx, %rax), %r11
    
    mov %r10, %rax
    inc %rax
    imul $56, %rax
    lea (%rsi, %rax), %r12
    
    mov %r10, %rax
    imul $40, %rax
    mov 8(%rsp), %r9
    lea (%r9, %rax), %r13
    
    movsd (%r11), %xmm0
    movsd 8(%r11), %xmm1
    movsd 32(%r11), %xmm2
    movsd (%r12), %xmm3
    movsd 8(%r12), %xmm4
    movsd 32(%r12), %xmm5
    
    movsd (%rsp), %xmm6
    xorpd %xmm7, %xmm7
    xor %r14, %r14
    
    comisd %xmm7, %xmm0
    jbe .skip_rL
    comisd %xmm0, %xmm6
    jbe .skip_rL
    mov $1, %r14
.skip_rL:
    test %r14, %r14
    jnz .do_zero
    
    comisd %xmm7, %xmm3
    jbe .skip_rR
    comisd %xmm3, %xmm6
    jbe .skip_rR
    mov $1, %r14
.skip_rR:
    test %r14, %r14
    jnz .do_zero
    
    comisd %xmm7, %xmm2
    jbe .skip_pL
    comisd %xmm2, %xmm6
    jbe .skip_pL
    mov $1, %r14
.skip_pL:
    test %r14, %r14
    jnz .do_zero
    
    comisd %xmm7, %xmm5
    jbe .skip_pR
    comisd %xmm5, %xmm6
    jbe .skip_pR
    mov $1, %r14
.skip_pR:
    test %r14, %r14
    jnz .do_zero
    
    movsd 40(%r11), %xmm6
    mulsd %xmm2, %xmm6
    divsd %xmm0, %xmm6
    sqrtsd %xmm6, %xmm6
    
    movsd 40(%r12), %xmm7
    mulsd %xmm5, %xmm7
    divsd %xmm3, %xmm7
    sqrtsd %xmm7, %xmm7
    
    movsd %xmm1, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm4, %xmm9
    subsd %xmm7, %xmm9
    comisd %xmm9, %xmm8
    jbe .sl_ok
    movsd %xmm9, %xmm8
.sl_ok:
    
    movsd %xmm1, %xmm9
    addsd %xmm6, %xmm9
    movsd %xmm4, %xmm10
    addsd %xmm7, %xmm10
    comisd %xmm10, %xmm9
    jae .sr_ok
    movsd %xmm10, %xmm9
.sr_ok:
    
    movsd %xmm1, %xmm10
    mulsd %xmm10, %xmm10
    movsd 16(%r11), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    movsd 24(%r11), %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    
    movsd %xmm4, %xmm11
    mulsd %xmm11, %xmm11
    movsd 16(%r12), %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    movsd 24(%r12), %xmm12
    mulsd %xmm12, %xmm12
    addsd %xmm12, %xmm11
    
    movsd %xmm0, 16(%rsp)
    movsd %xmm1, 24(%rsp)
    movsd %xmm2, 32(%rsp)
    movsd %xmm3, 40(%rsp)
    movsd %xmm4, 48(%rsp)
    movsd %xmm5, 56(%rsp)
    movsd %xmm8, 64(%rsp)
    movsd %xmm9, 72(%rsp)
    movsd 16(%r11), %xmm0
    movsd 24(%r11), %xmm1
    movsd 48(%r11), %xmm2
    movsd 16(%r12), %xmm3
    movsd 24(%r12), %xmm4
    movsd 48(%r12), %xmm5
    movsd %xmm0, 80(%rsp)
    movsd %xmm1, 88(%rsp)
    movsd %xmm2, 96(%rsp)
    movsd %xmm3, 104(%rsp)
    movsd %xmm4, 112(%rsp)
    movsd %xmm5, 120(%rsp)
    movsd %xmm10, 128(%rsp)
    movsd %xmm11, 136(%rsp)
    movsd 40(%r11), %xmm0
    movsd 40(%r12), %xmm1
    movsd %xmm0, 144(%rsp)
    movsd %xmm1, 152(%rsp)
    
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 16(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    movsd 16(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    movsd 16(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    movsd 16(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    mulsd .LC0(%rip), %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    
    movsd 40(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    movsd 40(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    movsd 40(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    movsd 40(%rsp), %xmm0
    mulsd 112(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    movsd 40(%rsp), %xmm0
    mulsd 136(%rsp), %xmm0
    mulsd .LC0(%rip), %xmm0
    addsd 120(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    
    movsd 16(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    movsd 240(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    movsd 240(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    movsd 240(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    movsd 192(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    
    movsd 40(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    movsd 288(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)
    movsd 288(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0
    addsd 56(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    movsd 288(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)
    movsd 288(%rsp), %xmm0
    mulsd 112(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    movsd 232(%rsp), %xmm0
    addsd 56(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)
    
    test %r8, %r8
    jz .no_hybrid
    
    mov (%rcx, %r10, 8), %r14
    test %r14, %r14
    jnz .yes_hybrid
    mov 8(%rcx, %r10, 8), %r14
    test %r14, %r14
    jz .no_hybrid
    
.yes_hybrid:
    movsd 64(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .h_use_FL
    
    movsd 72(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .h_use_FR
    
    movsd 72(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)
    
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)
    
    xor %ecx, %ecx
.h_hll_loop:
    cmp $5, %ecx
    jge .next_f
    
    movsd 72(%rsp), %xmm0
    mulsd 248(%rsp, %rcx, 8), %xmm0
    movsd 64(%rsp), %xmm1
    mulsd 296(%rsp, %rcx, 8), %xmm1
    subsd %xmm1, %xmm0
    
    movsd 344(%rsp), %xmm1
    movsd 208(%rsp, %rcx, 8), %xmm2
    movsd 168(%rsp, %rcx, 8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    divsd 336(%rsp), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .h_hll_loop
    
.h_use_FL:
    xor %ecx, %ecx
.h_fl_loop:
    cmp $5, %ecx
    jge .next_f
    movsd 248(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .h_fl_loop
    
.h_use_FR:
    xor %ecx, %ecx
.h_fr_loop:
    cmp $5, %ecx
    jge .next_f
    movsd 296(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .h_fr_loop
    
.no_hybrid:
    movsd 64(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .use_FL
    
    movsd 40(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0
    movsd 72(%rsp), %xmm2
    subsd 48(%rsp), %xmm2
    mulsd %xmm2, %xmm0
    
    movsd 16(%rsp), %xmm2
    mulsd 24(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    subsd 24(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    addsd 32(%rsp), %xmm0
    subsd 56(%rsp), %xmm0
    
    movsd 40(%rsp), %xmm2
    movsd 72(%rsp), %xmm3
    subsd 48(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    movsd 16(%rsp), %xmm3
    movsd 64(%rsp), %xmm4
    subsd 24(%rsp), %xmm4
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    divsd %xmm2, %xmm0
    movsd %xmm0, 352(%rsp)
    
    movsd 64(%rsp), %xmm0
    subsd 24(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    
    movsd 64(%rsp), %xmm0
    subsd 352(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)
    
    movsd 72(%rsp), %xmm0
    subsd 48(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)
    
    movsd 72(%rsp), %xmm0
    subsd 352(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)
    
    movsd 16(%rsp), %xmm0
    mulsd 360(%rsp), %xmm0
    movsd 352(%rsp), %xmm1
    subsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)
    
    movsd 352(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .qs_ge_0
    
    movsd 72(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .use_FR
    
    movsd 200(%rsp), %xmm0
    mulsd 376(%rsp), %xmm0
    divsd 384(%rsp), %xmm0
    movsd %xmm0, 400(%rsp)
    
    movsd 400(%rsp), %xmm0
    mulsd 352(%rsp), %xmm0
    movsd %xmm0, 408(%rsp)
    
    movsd 216(%rsp), %xmm0
    mulsd 376(%rsp), %xmm0
    divsd 384(%rsp), %xmm0
    movsd %xmm0, 416(%rsp)
    
    movsd 224(%rsp), %xmm0
    mulsd 376(%rsp), %xmm0
    divsd 384(%rsp), %xmm0
    movsd %xmm0, 424(%rsp)
    
    movsd 232(%rsp), %xmm0
    mulsd 376(%rsp), %xmm0
    divsd 384(%rsp), %xmm0
    
    movsd 392(%rsp), %xmm1
    mulsd 352(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    mulsd 48(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd 384(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 432(%rsp)
    
    movsd 72(%rsp), %xmm0
    movsd %xmm0, 440(%rsp)
    
    xor %ecx, %ecx
.e_loop_r:
    cmp $5, %ecx
    jge .next_f
    movsd 400(%rsp, %rcx, 8), %xmm0
    subsd 200(%rsp, %rcx, 8), %xmm0
    mulsd 440(%rsp), %xmm0
    addsd 296(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .e_loop_r
    
.qs_ge_0:
    movsd 72(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .use_FR
    
    movsd 160(%rsp), %xmm0
    mulsd 360(%rsp), %xmm0
    divsd 368(%rsp), %xmm0
    movsd %xmm0, 400(%rsp)
    
    movsd 400(%rsp), %xmm0
    mulsd 352(%rsp), %xmm0
    movsd %xmm0, 408(%rsp)
    
    movsd 176(%rsp), %xmm0
    mulsd 360(%rsp), %xmm0
    divsd 368(%rsp), %xmm0
    movsd %xmm0, 416(%rsp)
    
    movsd 184(%rsp), %xmm0
    mulsd 360(%rsp), %xmm0
    divsd 368(%rsp), %xmm0
    movsd %xmm0, 424(%rsp)
    
    movsd 192(%rsp), %xmm0
    mulsd 360(%rsp), %xmm0
    divsd 368(%rsp), %xmm0
    
    movsd 392(%rsp), %xmm1
    mulsd 352(%rsp), %xmm1
    movsd 32(%rsp), %xmm2
    mulsd 24(%rsp), %xmm2
    subsd %xmm2, %xmm1
    divsd 368(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 432(%rsp)
    
    movsd 64(%rsp), %xmm0
    movsd %xmm0, 440(%rsp)
    
    xor %ecx, %ecx
.e_loop_l:
    cmp $5, %ecx
    jge .next_f
    movsd 400(%rsp, %rcx, 8), %xmm0
    subsd 160(%rsp, %rcx, 8), %xmm0
    mulsd 440(%rsp), %xmm0
    addsd 248(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .e_loop_l
    
.use_FL:
    xor %ecx, %ecx
.fl_loop:
    cmp $5, %ecx
    jge .next_f
    movsd 248(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .fl_loop
    
.use_FR:
    xor %ecx, %ecx
.fr_loop:
    cmp $5, %ecx
    jge .next_f
    movsd 296(%rsp, %rcx, 8), %xmm0
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .fr_loop
    
.do_zero:
    xorpd %xmm0, %xmm0
    xor %ecx, %ecx
.z_loop:
    cmp $5, %ecx
    jge .next_f
    movsd %xmm0, (%r13, %rcx, 8)
    inc %ecx
    jmp .z_loop
    
.next_f:
    inc %r10
    jmp .loop_f
    
.done_loop:
    add $576, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

.LC0:
    .double 0.5
