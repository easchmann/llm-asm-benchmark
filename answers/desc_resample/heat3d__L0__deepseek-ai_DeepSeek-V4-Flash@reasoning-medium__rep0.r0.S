.text
.globl heat3d
# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r14          # tsteps
    mov %rsi, %r12          # n
    mov %rdx, %rbx          # A
    mov %rcx, %rbp          # B

    # r13 = n^2
    mov %r12, %rax
    imul %r12, %rax
    mov %rax, %r13

    # r15 = n-1
    mov %r12, %r15
    sub $1, %r15

    xor %rdi, %rdi          # t = 0
t_loop:
    cmp %r14, %rdi
    jge done

    # ---------------- Phase 1: B = stencil(A) ----------------
    mov $1, %r8             # i = 1
i_loop_p1:
    cmp %r15, %r8
    jge end_i_p1
    mov $1, %r9             # j = 1
j_loop_p1:
    cmp %r15, %r9
    jge end_j_p1
    mov $1, %r10            # k = 1
k_loop_p1:
    cmp %r15, %r10
    jge end_k_p1

    # index = i*n^2 + j*n + k
    mov %r8, %rax
    imul %r13, %rax
    mov %r9, %rcx
    imul %r12, %rcx
    add %rcx, %rax
    add %r10, %rax
    mov %rax, %r11

    # sum = A[i+1,j,k] + A[i-1,j,k] + A[i,j+1,k] + A[i,j-1,k] + A[i,j,k+1] + A[i,j,k-1]
    mov %r11, %rdx
    add %r13, %rdx
    movsd (%rbx,%rdx,8), %xmm0
    mov %r11, %rdx
    sub %r13, %rdx
    addsd (%rbx,%rdx,8), %xmm0
    mov %r11, %rdx
    add %r12, %rdx
    addsd (%rbx,%rdx,8), %xmm0
    mov %r11, %rdx
    sub %r12, %rdx
    addsd (%rbx,%rdx,8), %xmm0
    mov %r11, %rdx
    add $1, %rdx
    addsd (%rbx,%rdx,8), %xmm0
    mov %r11, %rdx
    sub $1, %rdx
    addsd (%rbx,%rdx,8), %xmm0

    mulsd const_125(%rip), %xmm0
    movsd (%rbx,%r11,8), %xmm1
    mulsd const_25(%rip), %xmm1
    addsd %xmm1, %xmm0

    movsd %xmm0, (%rbp,%r11,8)

    inc %r10
    jmp k_loop_p1
end_k_p1:
    inc %r9
    jmp j_loop_p1
end_j_p1:
    inc %r8
    jmp i_loop_p1
end_i_p1:

    # ---------------- Phase 2: A = stencil(B) ----------------
    mov $1, %r8
i_loop_p2:
    cmp %r15, %r8
    jge end_i_p2
    mov $1, %r9
j_loop_p2:
    cmp %r15, %r9
    jge end_j_p2
    mov $1, %r10
k_loop_p2:
    cmp %r15, %r10
    jge end_k_p2

    # index = i*n^2 + j*n + k
    mov %r8, %rax
    imul %r13, %rax
    mov %r9, %rcx
    imul %r12, %rcx
    add %rcx, %rax
    add %r10, %rax
    mov %rax, %r11

    # sum = B[i+1,j,k] + B[i-1,j,k] + B[i,j+1,k] + B[i,j-1,k] + B[i,j,k+1] + B[i,j,k-1]
    mov %r11, %rdx
    add %r13, %rdx
    movsd (%rbp,%rdx,8), %xmm0
    mov %r11, %rdx
    sub %r13, %rdx
    addsd (%rbp,%rdx,8), %xmm0
    mov %r11, %rdx
    add %r12, %rdx
    addsd (%rbp,%rdx,8), %xmm0
    mov %r11, %rdx
    sub %r12, %rdx
    addsd (%rbp,%rdx,8), %xmm0
    mov %r11, %rdx
    add $1, %rdx
    addsd (%rbp,%rdx,8), %xmm0
    mov %r11, %rdx
    sub $1, %rdx
    addsd (%rbp,%rdx,8), %xmm0

    mulsd const_125(%rip), %xmm0
    movsd (%rbp,%r11,8), %xmm1
    mulsd const_25(%rip), %xmm1
    addsd %xmm1, %xmm0

    movsd %xmm0, (%rbx,%r11,8)

    inc %r10
    jmp k_loop_p2
end_k_p2:
    inc %r9
    jmp j_loop_p2
end_j_p2:
    inc %r8
    jmp i_loop_p2
end_i_p2:

    inc %rdi
    jmp t_loop

done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.section .rodata
.align 8
const_125:
    .double 0.125
const_25:
    .double 0.25
