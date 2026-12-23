.globl gemver
.type gemver, @function
gemver:
    pushq rbp
    movq rsp, rbp
    pushq rbx
    pushq r12
    pushq r13
    pushq r14
    pushq r15
    subq $16, rsp
    
    movq rdi, r12            # r12 = n
    movsd xmm0, [rsp]        # save alpha at [rsp]
    movsd xmm1, [rsp+8]      # save beta at [rsp+8]
    
    # Stack arguments (relative to rbp, after push instructions)
    movq [rbp+16], rbx       # rbx = w
    movq [rbp+24], r10       # r10 = x
    movq [rbp+32], r11       # r11 = y
    movq [rbp+40], r13       # r13 = z
    
    # Registers already set:
    # rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    
    cmpq $0, r12
    jle .done
    
    # Phase 1: A = A + u1*v1 + u2*v2
    xorq r14, r14            # i = 0
.loop1_i:
    cmpq r14, r12
    jge .phase2
    
    xorq r15, r15            # j = 0
.loop1_j:
    cmpq r15, r12
    jge .loop1_i_next
    
    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq r14, rax
    imulq r12, rax
    addq r15, rax
    
    movsd (rsi,rax,8), xmm2     # A[i*n+j]
    movsd (rdx,r14,8), xmm3     # u1[i]
    movsd (rcx,r15,8), xmm4     # v1[j]
    mulsd xmm4, xmm3
    movsd (r8,r14,8), xmm5      # u2[i]
    movsd (r9,r15,8), xmm6      # v2[j]
    mulsd xmm6, xmm5
    addsd xmm5, xmm3
    addsd xmm3, xmm2
    movsd xmm2, (rsi,rax,8)
    
    incq r15
    jmp .loop1_j
    
.loop1_i_next:
    incq r14
    jmp .loop1_i
    
.phase2:
    # x[i] += beta * A[j*n+i] * y[j] for all j
    xorq r14, r14            # i = 0
.loop2_i:
    cmpq r14, r12
    jge .phase3
    
    xorq r15, r15            # j = 0
.loop2_j:
    cmpq r15, r12
    jge .loop2_i_next
    
    # x[i] += beta * A[j*n+i] * y[j]
    movq r15, rax
    imulq r12, rax
    addq r14, rax
    
    movsd (r10,r14,8), xmm2     # x[i]
    movsd [rsp+8], xmm3         # beta
    movsd (rsi,rax,8), xmm4     # A[j*n+i]
    movsd (r11,r15,8), xmm5     # y[j]
    mulsd xmm5, xmm4
    mulsd xmm4, xmm3
    addsd xmm3, xmm2
    movsd xmm2, (r10,r14,8)
    
    incq r15
    jmp .loop2_j
    
.loop2_i_next:
    incq r14
    jmp .loop2_i
    
.phase3:
    # x[i] += z[i]
    xorq r14, r14
.loop3:
    cmpq r14, r12
    jge .phase4
    
    movsd (r10,r14,8), xmm2     # x[i]
    movsd (r13,r14,8), xmm3     # z[i]
    addsd xmm3, xmm2
    movsd xmm2, (r10,r14,8)
    
    incq r14
    jmp .loop3
    
.phase4:
    # w[i] += alpha * A[i*n+j] * x[j]
    xorq r14, r14            # i = 0
.loop4_i:
    cmpq r14, r12
    jge .done
    
    xorq r15, r15            # j = 0
.loop4_j:
    cmpq r15, r12
    jge .loop4_i_next
    
    # w[i] += alpha * A[i*n+j] * x[j]
    movq r14, rax
    imulq r12, rax
    addq r15, rax
    
    movsd (rbx,r14,8), xmm2     # w[i]
    movsd [rsp], xmm3           # alpha
    movsd (rsi,rax,8), xmm4     # A[i*n+j]
    movsd (r10,r15,8), xmm5     # x[j]
    mulsd xmm5, xmm4
    mulsd xmm4, xmm3
    addsd xmm3, xmm2
    movsd xmm2, (rbx,r14,8)
    
    incq r15
    jmp .loop4_j
    
.loop4_i_next:
    incq r14
    jmp .loop4_i
    
.done:
    addq $16, rsp
    popq r15
    popq r14
    popq r13
    popq r12
    popq rbx
    popq rbp
    ret
