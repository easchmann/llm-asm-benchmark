.text
.globl mm3

# void mm3(long ni, long nj, long nk, long nl, long nm, double *E, const double *A, const double *B, double *F, const double *C, const double *D, double *G)
# 
# Arguments (System V AMD64):
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# r8 = nm
# r9 = E
# [rsp+8] = A (after CALL, before our prologue)
# [rsp+16] = B
# [rsp+24] = F
# [rsp+32] = C
# [rsp+40] = D
# [rsp+48] = G

mm3:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    
    # After prologue, arguments on stack are at:
    # [rsp+112] = A, [rsp+120] = B, [rsp+128] = F
    # [rsp+136] = C, [rsp+144] = D, [rsp+152] = G
    
    # Save dimensions in callee-saved registers
    mov %rdi, %r12       # r12 = ni
    mov %rsi, %r13       # r13 = nj
    mov %rdx, %r14       # r14 = nk
    mov %rcx, %r15       # r15 = nl
    
    # Save parameters to stack-allocated space
    mov %r8, 0(%rsp)     # [rsp+0] = nm
    mov %r9, 8(%rsp)     # [rsp+8] = E
    
    mov 112(%rsp), %rax
    mov %rax, 16(%rsp)   # [rsp+16] = A
    mov 120(%rsp), %rax
    mov %rax, 24(%rsp)   # [rsp+24] = B
    mov 128(%rsp), %rax
    mov %rax, 32(%rsp)   # [rsp+32] = F
    mov 136(%rsp), %rax
    mov %rax, 40(%rsp)   # [rsp+40] = C
    mov 144(%rsp), %rax
    mov %rax, 48(%rsp)   # [rsp+48] = D
    mov 152(%rsp), %rax
    mov %rax, 56(%rsp)   # [rsp+56] = G
    
    # ===== Compute E = A * B (ni x nk times nk x nj = ni x nj) =====
    xor %r10, %r10       # r10 = i
loop_e_i:
    cmp %r12, %r10
    jge loop_e_done
    
    xor %r11, %r11       # r11 = j
loop_e_j:
    cmp %r13, %r11
    jge loop_e_i_next
    
    xorpd %xmm0, %xmm0   # sum = 0.0
    xor %rbx, %rbx       # rbx = k
    
loop_e_k:
    cmp %r14, %rbx
    jge loop_e_store
    
    # A[i,k] where A has nk columns
    mov 16(%rsp), %rax   # A base
    mov %r10, %rcx
    imul %r14, %rcx      # i * nk
    add %rbx, %rcx       # i * nk + k
    movsd (%rax, %rcx, 8), %xmm1
    
    # B[k,j] where B has nj columns
    mov 24(%rsp), %rax   # B base
    mov %rbx, %rcx
    imul %r13, %rcx      # k * nj
    add %r11, %rcx       # k * nj + j
    movsd (%rax, %rcx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rbx
    jmp loop_e_k
    
loop_e_store:
    mov 8(%rsp), %rax    # E base
    mov %r10, %rcx
    imul %r13, %rcx      # i * nj
    add %r11, %rcx       # i * nj + j
    movsd %xmm0, (%rax, %rcx, 8)
    
    inc %r11
    jmp loop_e_j
    
loop_e_i_next:
    inc %r10
    jmp loop_e_i
    
loop_e_done:
    # ===== Compute F = C * D (nj x nm times nm x nl = nj x nl) =====
    xor %r10, %r10       # r10 = i
loop_f_i:
    cmp %r13, %r10       # nj
    jge loop_f_done
    
    xor %r11, %r11       # r11 = j
loop_f_j:
    cmp %r15, %r11       # nl
    jge loop_f_i_next
    
    xorpd %xmm0, %xmm0   # sum = 0.0
    xor %rbx, %rbx       # rbx = k
    
loop_f_k:
    cmp 0(%rsp), %rbx    # nm
    jge loop_f_store
    
    # C[i,k] where C has nm columns
    mov 40(%rsp), %rax   # C base
    mov %r10, %rcx
    mov 0(%rsp), %rdx    # nm
    imul %rdx, %rcx      # i * nm
    add %rbx, %rcx       # i * nm + k
    movsd (%rax, %rcx, 8), %xmm1
    
    # D[k,j] where D has nl columns
    mov 48(%rsp), %rax   # D base
    mov %rbx, %rcx
    imul %r15, %rcx      # k * nl
    add %r11, %rcx       # k * nl + j
    movsd (%rax, %rcx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rbx
    jmp loop_f_k
    
loop_f_store:
    mov 32(%rsp), %rax   # F base
    mov %r10, %rcx
    imul %r15, %rcx      # i * nl
    add %r11, %rcx       # i * nl + j
    movsd %xmm0, (%rax, %rcx, 8)
    
    inc %r11
    jmp loop_f_j
    
loop_f_i_next:
    inc %r10
    jmp loop_f_i
    
loop_f_done:
    # ===== Compute G = E * F (ni x nj times nj x nl = ni x nl) =====
    xor %r10, %r10       # r10 = i
loop_g_i:
    cmp %r12, %r10       # ni
    jge loop_g_done
    
    xor %r11, %r11       # r11 = j
loop_g_j:
    cmp %r15, %r11       # nl
    jge loop_g_i_next
    
    xorpd %xmm0, %xmm0   # sum = 0.0
    xor %rbx, %rbx       # rbx = k
    
loop_g_k:
    cmp %r13, %rbx       # nj
    jge loop_g_store
    
    # E[i,k] where E has nj columns
    mov 8(%rsp), %rax    # E base
    mov %r10, %rcx
    imul %r13, %rcx      # i * nj
    add %rbx, %rcx       # i * nj + k
    movsd (%rax, %rcx, 8), %xmm1
    
    # F[k,j] where F has nl columns
    mov 32(%rsp), %rax   # F base
    mov %rbx, %rcx
    imul %r15, %rcx      # k * nl
    add %r11, %rcx       # k * nl + j
    movsd (%rax, %rcx, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rbx
    jmp loop_g_k
    
loop_g_store:
    mov 56(%rsp), %rax   # G base
    mov %r10, %rcx
    imul %r15, %rcx      # i * nl
    add %r11, %rcx       # i * nl + j
    movsd %xmm0, (%rax, %rcx, 8)
    
    inc %r11
    jmp loop_g_j
    
loop_g_i_next:
    inc %r10
    jmp loop_g_i
    
loop_g_done:
    # Epilogue
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
