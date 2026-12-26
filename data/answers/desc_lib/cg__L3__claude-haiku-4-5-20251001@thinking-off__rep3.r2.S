.globl cg

cg:
    pushq %rbp
    movq %rsp, %rbp
    
    movq 16(%rsp), %r10
    
    subq $96, %rsp
    
    movq %rbx, -8(%rbp)
    movq %r12, -16(%rbp)
    movq %r13, -24(%rbp)
    movq %r14, -32(%rbp)
    movq %r15, -40(%rbp)
    
    movq %rdi, -48(%rbp)
    movq %rsi, -56(%rbp)
    movq %rdx, -64(%rbp)
    movq %rcx, -72(%rbp)
    movq %r8, -80(%rbp)
    movq %r9, -88(%rbp)
    movq %r10, -96(%rbp)
    
    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, %r12
    
    movq %r10, %r13
    movq %r9, %r14
    movq %r8, %r15
    
    movq %r9, %rsi
    movq %r10, %rdi
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rdi
    addq %rax, %rdi
    
    call do_laplacian
    
    movq %r15, %rsi
    movq %r13, %rdi
    movq %r13, %rax
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    addq %rcx, %rax
    movq %r12, %rcx
    
.Linit_residual:
    movsd (%rsi), %xmm0
    subsd (%rax), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rax
    addq $8, %rdi
    decq %rcx
    jnz .Linit_residual
    
    movq %r13, %rsi
    movq %r13, %rdi
    movq %r12, %rcx
    shlq $3, %rcx
    addq %rcx, %rdi
    movq %r12, %rcx
    
.Lcopy_r_to_p:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lcopy_r_to_p
    
    movq -72(%rbp), %r8
    testq %r8, %r8
    jz .Liter_done
    
.Liter_loop:
    movq %r13, %rsi
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rsi
    movq %r13, %rdi
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rdi
    addq %rax, %rdi
    
    call do_laplacian
    
    movq %r13, %rsi
    movq %r12, %rcx
    pxor %xmm8, %xmm8
    
.Lcompute_rr:
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm8
    addq $8, %rsi
    decq %rcx
    jnz .Lcompute_rr
    
    movq %r13, %rsi
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rsi
    movq %r13, %rdi
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rdi
    addq %rax, %rdi
    movq %r12, %rcx
    pxor %xmm9, %xmm9
    
.Lcompute_pAp:
    movsd (%rsi), %xmm0
    mulsd (%rdi), %xmm0
    addsd %xmm0, %xmm9
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lcompute_pAp
    
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    
    movq %r14, %rsi
    movq %r13, %rdi
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rdi
    movq %r12, %rcx
    
.Lupdate_x:
    movsd (%rsi), %xmm0
    movsd (%rdi), %xmm1
    mulsd %xmm10, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lupdate_x
    
    movq %r13, %rsi
    movq %r13, %rdi
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rdi
    addq %rax, %rdi
    movq %r12, %rcx
    
.Lupdate_r:
    movsd (%rsi), %xmm0
    movsd (%rdi), %xmm1
    mulsd %xmm10, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lupdate_r
    
    movq %r13, %rsi
    movq %r12, %rcx
    pxor %xmm11, %xmm11
    
.Lcompute_new_rr:
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm11
    addq $8, %rsi
    decq %rcx
    jnz .Lcompute_new_rr
    
    movsd %xmm11, %xmm12
    divsd %xmm8, %xmm12
    
    movq %r13, %rsi
    movq %r13, %rdi
    movq %r12, %rax
    shlq $3, %rax
    addq %rax, %rdi
    movq %r12, %rcx
    
.Lupdate_p:
    movsd (%rsi), %xmm0
    movsd (%rdi), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lupdate_p
    
    decq %r8
    jnz .Liter_loop
    
.Liter_done:
    movq %r13, %rsi
    movq %r12, %rcx
    pxor %xmm0, %xmm0
    
.Lfinal_rr:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    decq %rcx
    jnz .Lfinal_rr
    
    movq -8(%rbp), %rbx
    movq -16(%rbp), %r12
    movq -24(%rbp), %r13
    movq -32(%rbp), %r14
    movq -40(%rbp), %r15
    
    leave
    ret

do_laplacian:
    pushq %rbp
    movq %rsp, %rbp
    
    pushq %rbx
    subq $16, %rsp
    
    movq -48(%rbp), %r8
    movq -56(%rbp), %r9
    movq -64(%rbp), %r10
    movq %r12, -64(%rsp)
    movq %r12, %r11
    
    xorq %rax, %rax
    
.Lap_i:
    cmpq %r8, %rax
    jge .Lap_done
    
    xorq %rbx, %rbx
    
.Lap_j:
    cmpq %r9, %rbx
    jge .Lap_j_done
    
    xorq %rcx, %rcx
    
.Lap_k:
    cmpq %r10, %rcx
    jge .Lap_k_done
    
    movq %rax, %rdx
    imulq %r9, %rdx
    addq %rbx, %rdx
    imulq %r10, %rdx
    addq %rcx, %rdx
    
    movsd (%rsi,%rdx,8), %xmm0
    mulsd const_6(%rip), %xmm0
    
    cmpq $0, %rax
    je .Skip_im1
    movq %rax, %r12
    decq %r12
    imulq %r9, %r12
    addq %rbx, %r12
    imulq %r10, %r12
    addq %rcx, %r12
    movsd (%rsi,%r12,8), %xmm1
    subsd %xmm1, %xmm0
.Skip_im1:
    
    movq %rax, %r12
    incq %r12
    cmpq %r8, %r12
    jge .Skip_ip1
    imulq %r9, %r12
    addq %rbx, %r12
    imulq %r10, %r12
    addq %rcx, %r12
    movsd (%rsi,%r12,8), %xmm1
    subsd %xmm1, %xmm0
.Skip_ip1:
    
    cmpq $0, %rbx
    je .Skip_jm1
    movq %rax, %r12
    imulq %r9, %r12
    movq %rbx, %rdx
    decq %rdx
    addq %rdx, %r12
    imulq %r10, %r12
    addq %rcx, %r12
    movsd (%rsi,%r12,8), %xmm1
    subsd %xmm1, %xmm0
.Skip_jm1:
    
    movq %rbx, %r12
    incq %r12
    cmpq %r9, %r12
    jge .Skip_jp1
    movq %rax, %rdx
    imulq %r9, %rdx
    addq %r12, %rdx
    imulq %r10, %rdx
    addq %rcx, %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Skip_jp1:
    
    cmpq $0, %rcx
    je .Skip_km1
    movq %rax, %r12
    imulq %r9, %r12
    addq %rbx, %r12
    imulq %r10, %r12
    movq %rcx, %rdx
    decq %rdx
    addq %rdx, %r12
    movsd (%rsi,%r12,8), %xmm1
    subsd %xmm1, %xmm0
.Skip_km1:
    
    movq %rcx, %r12
    incq %r12
    cmpq %r10, %r12
    jge .Skip_kp1
    movq %rax, %rdx
    imulq %r9, %rdx
    addq %rbx, %rdx
    imulq %r10, %rdx
    addq %r12, %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Skip_kp1:
    
    movq %rax, %r12
    imulq %r9, %r12
    addq %rbx, %r12
    imulq %r10, %r12
    addq %rcx, %r12
    movsd %xmm0, (%rdi,%r12,8)
    
    incq %rcx
    jmp .Lap_k
    
.Lap_k_done:
    incq %rbx
    jmp .Lap_j
    
.Lap_j_done:
    incq %rax
    jmp .Lap_i
    
.Lap_done:
    addq $16, %rsp
    popq %rbx
    leave
    ret

.section .data
.align 8
const_6: .double 6.0
