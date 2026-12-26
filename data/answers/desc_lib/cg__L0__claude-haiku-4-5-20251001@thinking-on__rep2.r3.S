.text
.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    mov %r9, 8(%rsp)
    mov 16(%rbp), %r10
    mov %r10, 16(%rsp)
    
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, (%rsp)
    
    mov %r10, 24(%rsp)
    lea (%r10,%rax,8), %r10
    mov %r10, 32(%rsp)
    lea (%r10,%rax,8), %r10
    mov %r10, 40(%rsp)
    
    mov 8(%rsp), %r8
    xor %rax, %rax
    
loop_i_1:
    cmp %r12, %rax
    jge done_i_1
    xor %rcx, %rcx
    
loop_j_1:
    cmp %r13, %rcx
    jge next_i_1
    xor %rdx, %rdx
    
loop_k_1:
    cmp %r14, %rdx
    jge next_j_1
    
    mov %rax, %rsi
    imul %r13, %rsi
    add %rcx, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    
    movsd (%r8,%rsi,8), %xmm0
    movsd const_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    test %rax, %rax
    jz skip_i_min1
    mov %r13, %r10
    imul %r14, %r10
    mov %rsi, %r11
    sub %r10, %r11
    subsd (%r8,%r11,8), %xmm0
skip_i_min1:
    
    mov %rax, %r10
    inc %r10
    cmp %r12, %r10
    jge skip_i_pl1
    mov %r13, %r10
    imul %r14, %r10
    mov %rsi, %r11
    add %r10, %r11
    subsd (%r8,%r11,8), %xmm0
skip_i_pl1:
    
    test %rcx, %rcx
    jz skip_j_min1
    mov %rsi, %r10
    sub %r14, %r10
    subsd (%r8,%r10,8), %xmm0
skip_j_min1:
    
    mov %rcx, %r10
    inc %r10
    cmp %r13, %r10
    jge skip_j_pl1
    mov %rsi, %r10
    add %r14, %r10
    subsd (%r8,%r10,8), %xmm0
skip_j_pl1:
    
    test %rdx, %rdx
    jz skip_k_min1
    mov %rsi, %r10
    dec %r10
    subsd (%r8,%r10,8), %xmm0
skip_k_min1:
    
    mov %rdx, %r10
    inc %r10
    cmp %r14, %r10
    jge skip_k_pl1
    mov %rsi, %r10
    inc %r10
    subsd (%r8,%r10,8), %xmm0
skip_k_pl1:
    
    mov 40(%rsp), %r10
    movsd %xmm0, (%r10,%rsi,8)
    
    inc %rdx
    jmp loop_k_1
next_j_1:
    inc %rcx
    jmp loop_j_1
next_i_1:
    inc %rax
    jmp loop_i_1
done_i_1:
    
    mov (%rsp), %rcx
    xor %rdx, %rdx
    mov 24(%rsp), %r8
    mov 32(%rsp), %r9
    mov 40(%rsp), %r10
    
init_loop:
    cmp %rcx, %rdx
    jge init_done
    movsd (%rbx,%rdx,8), %xmm0
    movsd (%r10,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rdx,8)
    movsd %xmm0, (%r9,%rdx,8)
    inc %rdx
    jmp init_loop
init_done:
    
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx
dot_rr_init:
    cmp %rcx, %rdx
    jge dot_rr_init_done
    movsd (%r8,%rdx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp dot_rr_init
dot_rr_init_done:
    movsd %xmm0, 48(%rsp)
    
    xor %r11, %r11
cg_loop:
    cmp %r15, %r11
    jge cg_done
    
    mov 32(%rsp), %rax
    xor %rdi, %rdi
    
loop_i_2:
    cmp %r12, %rdi
    jge done_i_2
    xor %rsi, %rsi
loop_j_2:
    cmp %r13, %rsi
    jge next_i_2
    xor %rdx, %rdx
loop_k_2:
    cmp %r14, %rdx
    jge next_j_2
    
    mov %rdi, %r10
    imul %r13, %r10
    add %rsi, %r10
    imul %r14, %r10
    add %rdx, %r10
    
    movsd (%rax,%r10,8), %xmm0
    movsd const_6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    test %rdi, %rdi
    jz skip2_i_min
    mov %r13, %r9
    imul %r14, %r9
    mov %r10, %rbx
    sub %r9, %rbx
    subsd (%rax,%rbx,8), %xmm0
skip2_i_min:
    
    mov %rdi, %r9
    inc %r9
    cmp %r12, %r9
    jge skip2_i_pl
    mov %r13, %r9
    imul %r14, %r9
    mov %r10, %rbx
    add %r9, %rbx
    subsd (%rax,%rbx,8), %xmm0
skip2_i_pl:
    
    test %rsi, %rsi
    jz skip2_j_min
    mov %r10, %r9
    sub %r14, %r9
    subsd (%rax,%r9,8), %xmm0
skip2_j_min:
    
    mov %rsi, %r9
    inc %r9
    cmp %r13, %r9
    jge skip2_j_pl
    mov %r10, %r9
    add %r14, %r9
    subsd (%rax,%r9,8), %xmm0
skip2_j_pl:
    
    test %rdx, %rdx
    jz skip2_k_min
    mov %r10, %r9
    dec %r9
    subsd (%rax,%r9,8), %xmm0
skip2_k_min:
    
    mov %rdx, %r9
    inc %r9
    cmp %r14, %r9
    jge skip2_k_pl
    mov %r10, %r9
    inc %r9
    subsd (%rax,%r9,8), %xmm0
skip2_k_pl:
    
    mov 40(%rsp), %r9
    movsd %xmm0, (%r9,%r10,8)
    
    inc %rdx
    jmp loop_k_2
next_j_2:
    inc %rsi
    jmp loop_j_2
next_i_2:
    inc %rdi
    jmp loop_i_2
done_i_2:
    
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx
    mov (%rsp), %rcx
    mov 32(%rsp), %r9
    mov 40(%rsp), %r10
dot_pq:
    cmp %rcx, %rdx
    jge dot_pq_done
    movsd (%r9,%rdx,8), %xmm1
    movsd (%r10,%rdx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    inc %rdx
    jmp dot_pq
dot_pq_done:
    movsd %xmm0, 56(%rsp)
    
    movsd 48(%rsp), %xmm0
    divsd 56(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)
    
    xor %rdx, %rdx
    mov 8(%rsp), %rax
    mov 24(%rsp), %r8
    mov 32(%rsp), %r9
    mov 40(%rsp), %r10
    mov (%rsp), %rcx
upd_xr:
    cmp %rcx, %rdx
    jge upd_xr_done
    movsd (%rax,%rdx,8), %xmm0
    movsd 48(%rsp), %xmm1
    movsd (%r9,%rdx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rax,%rdx,8)
    
    movsd (%r8,%rdx,8), %xmm0
    movsd 48(%rsp), %xmm1
    movsd (%r10,%rdx,8), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%r8,%rdx,8)
    
    inc %rdx
    jmp upd_xr
upd_xr_done:
    
    xorpd %xmm0, %xmm0
    xor %rdx, %rdx
dot_rr_new:
    cmp %rcx, %rdx
    jge dot_rr_new_done
    movsd (%r8,%rdx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rdx
    jmp dot_rr_new
dot_rr_new_done:
    movsd %xmm0, 56(%rsp)
    
    movsd 56(%rsp), %xmm0
    divsd 48(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    movsd %xmm1, 48(%rsp)
    movsd %xmm0, 56(%rsp)
    
    xor %rdx, %rdx
upd_p:
    cmp %rcx, %rdx
    jge upd_p_done
    movsd (%r8,%rdx,8), %xmm0
    movsd 56(%rsp), %xmm1
    movsd (%r9,%rdx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r9,%rdx,8)
    inc %rdx
    jmp upd_p
upd_p_done:
    
    inc %r11
    jmp cg_loop
    
cg_done:
    movsd 48(%rsp), %xmm0
    
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
const_6: .double 6.0
