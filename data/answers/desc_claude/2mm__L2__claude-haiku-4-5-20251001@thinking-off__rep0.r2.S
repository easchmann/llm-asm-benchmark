.text
.globl mm2

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, 
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Arguments (System V AMD64 ABI):
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# xmm0 = alpha
# xmm1 = beta
# r8 = tmp
# r9 = A
# r10 = B
# r11 = C
# [rsp+8] = D (at entry, before any pushes)

mm2:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # At this point, [rbp+16] contains D
    mov 16(%rbp), %rax      # D
    
    # Save arguments to stack
    mov %rdi, -8(%rbp)      # ni
    mov %rsi, -16(%rbp)     # nj
    mov %rdx, -24(%rbp)     # nk
    mov %rcx, -32(%rbp)     # nl
    mov %r8, -40(%rbp)      # tmp
    mov %r9, -48(%rbp)      # A
    mov %r10, -56(%rbp)     # B
    mov %r11, -64(%rbp)     # C
    mov %rax, -72(%rbp)     # D
    
    movsd %xmm0, -80(%rbp)  # alpha
    movsd %xmm1, -88(%rbp)  # beta
    
    # Phase 1: tmp = alpha * A * B
    # for i in 0..ni-1:
    #   for j in 0..nj-1:
    #     sum = 0
    #     for k in 0..nk-1:
    #       sum += A[i*nk + k] * B[k*nj + j]
    #     tmp[i*nj + j] = alpha * sum
    
    xor %rbx, %rbx          # i = 0
    
.loop_i_1:
    mov -8(%rbp), %rax      # ni
    cmp %rax, %rbx
    jge .phase2_start
    
    xor %r12, %r12          # j = 0
    mov -16(%rbp), %r13     # nj
    
.loop_j_1:
    cmp %r13, %r12
    jge .next_i_1
    
    xorpd %xmm2, %xmm2      # sum = 0.0
    xor %r14, %r14          # k = 0
    mov -24(%rbp), %r15     # nk
    
.loop_k_1:
    cmp %r15, %r14
    jge .end_k_1
    
    # A[i*nk + k]
    mov %rbx, %rax
    mov -24(%rbp), %rcx
    imul %rcx, %rax
    add %r14, %rax
    mov -48(%rbp), %r10     # A
    movsd (%r10,%rax,8), %xmm3
    
    # B[k*nj + j]
    mov %r14, %rax
    mov -16(%rbp), %rcx
    imul %rcx, %rax
    add %r12, %rax
    mov -56(%rbp), %r10     # B
    movsd (%r10,%rax,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r14
    jmp .loop_k_1
    
.end_k_1:
    # tmp[i*nj + j] = alpha * sum
    movsd -80(%rbp), %xmm3  # alpha
    mulsd %xmm3, %xmm2
    
    mov %rbx, %rax
    mov -16(%rbp), %rcx
    imul %rcx, %rax
    add %r12, %rax
    mov -40(%rbp), %r10     # tmp
    movsd %xmm2, (%r10,%rax,8)
    
    inc %r12
    jmp .loop_j_1
    
.next_i_1:
    inc %rbx
    jmp .loop_i_1
    
.phase2_start:
    # Phase 2: D = tmp * C + beta * D
    # for i in 0..ni-1:
    #   for l in 0..nl-1:
    #     sum = 0
    #     for j in 0..nj-1:
    #       sum += tmp[i*nj + j] * C[j*nl + l]
    #     D[i*nl + l] = sum + beta * D[i*nl + l]
    
    xor %rbx, %rbx          # i = 0
    mov -8(%rbp), %r13      # ni
    
.loop_i_2:
    cmp %r13, %rbx
    jge .done
    
    xor %r12, %r12          # l = 0
    mov -32(%rbp), %r14     # nl
    
.loop_l_2:
    cmp %r14, %r12
    jge .next_i_2
    
    xorpd %xmm2, %xmm2      # sum = 0.0
    xor %r15, %r15          # j = 0
    mov -16(%rbp), %r10     # nj
    
.loop_j_2:
    cmp %r10, %r15
    jge .end_j_2
    
    # tmp[i*nj + j]
    mov %rbx, %rax
    mov -16(%rbp), %rcx
    imul %rcx, %rax
    add %r15, %rax
    mov -40(%rbp), %r9      # tmp
    movsd (%r9,%rax,8), %xmm3
    
    # C[j*nl + l]
    mov %r15, %rax
    mov -32(%rbp), %rcx
    imul %rcx, %rax
    add %r12, %rax
    mov -64(%rbp), %r9      # C
    movsd (%r9,%rax,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .loop_j_2
    
.end_j_2:
    # D[i*nl + l] = sum + beta * D[i*nl + l]
    mov %rbx, %rax
    mov -32(%rbp), %rcx
    imul %rcx, %rax
    add %r12, %rax
    
    mov -72(%rbp), %r9      # D
    movsd (%r9,%rax,8), %xmm3
    movsd -88(%rbp), %xmm4  # beta
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9,%rax,8)
    
    inc %r12
    jmp .loop_l_2
    
.next_i_2:
    inc %rbx
    jmp .loop_i_2
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
