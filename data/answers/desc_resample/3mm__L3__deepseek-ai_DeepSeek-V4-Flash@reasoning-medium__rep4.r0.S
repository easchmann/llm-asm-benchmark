    .text
    .globl mm3

# Internal subroutine: matmul
# Input:
#   rdi = m (rows of A)
#   rsi = n (cols of B / C)
#   rdx = k (cols of A / rows of B)
#   rcx = A (pointer, row-major m x k)
#   r8  = B (pointer, row-major k x n)
#   r9  = C (pointer, row-major m x n)
# Output: none (C is overwritten)
# Preserves all callee-saved registers.
matmul:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # Move arguments to callee-saved registers
    mov rdi, r12    # m
    mov rsi, r13    # n
    mov rdx, r14    # k
    mov rcx, r15    # A
    mov r8,  rbx    # B
    mov r9,  rbp    # C

    xor rdi, rdi    # i = 0
.L_outer:
    cmp rdi, r12
    jge .L_done

    # Try vector block (j = 0..n-4 step 4)
    mov r13, r9
    sub $4, r9
    jl .L_rem_setup        # n < 4 -> scalar only

    xor rsi, rsi           # j = 0
.L_vec_j:
    vxorpd ymm0, ymm0, ymm0    # accumulator

    xor rdx, rdx           # p = 0
    # A + i*k
    mov rdi, rax
    imul r14, rax
    lea (r15, rax, 8), r10 # r10 = &A[i][0]

    # B + j
    lea (rbx, rsi, 8), r11 # r11 = &B[0][j]

    # n*8 for row stride
    mov r13, rcx
    shl $3, rcx

.L_vec_p:
    vbroadcastsd (%r10), ymm1
    vmovupd (%r11), ymm2
    vmulpd ymm1, ymm2, ymm1
    vaddpd ymm0, ymm0, ymm1

    inc rdx
    add $8, r10
    add rcx, r11
    cmp rdx, r14
    jl .L_vec_p

    # store C[i][j..j+3]
    mov rdi, rax
    imul r13, rax          # i*n
    add rsi, rax           # + j
    lea (rbp, rax, 8), r10
    vmovupd %ymm0, (%r10)

    add $4, rsi
    cmp rsi, r9
    jle .L_vec_j

.L_rem_setup:
    # remainder scalar part
    mov r13, rcx
    shl $3, rcx            # n*8 stride

.L_rem_loop:
    cmp rsi, r13
    jge .L_continue_i

    # dot product scalar
    xorpd xmm0, xmm0       # sum = 0
    xor rdx, rdx           # p = 0

    mov rdi, rax
    imul r14, rax
    lea (r15, rax, 8), r10 # &A[i][0]
    lea (rbx, rsi, 8), r11 # &B[0][j]

.L_rem_p:
    vmovsd (%r10), xmm1
    vmovsd (%r11), xmm2
    vmulsd xmm1, xmm2, xmm1
    vaddsd xmm0, xmm0, xmm1

    inc rdx
    add $8, r10
    add rcx, r11
    cmp rdx, r14
    jl .L_rem_p

    # store scalar
    mov rdi, rax
    imul r13, rax
    add rsi, rax
    lea (rbp, rax, 8), r10
    vmovsd %xmm0, (%r10)

    inc rsi
    jmp .L_rem_loop

.L_continue_i:
    inc rdi
    jmp .L_outer

.L_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

# The public function mm3
mm3:
    # preserve callee-saved registers
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15

    # align stack to 16 bytes and allocate 128 bytes for locals
    sub $8, %rsp
    sub $128, %rsp

    # Save sizes and pointers in local space (offsets relative to rsp)
    mov %rdi, 0(%rsp)     # ni
    mov %rsi, 8(%rsp)     # nj
    mov %rdx, 16(%rsp)    # nk
    mov %rcx, 24(%rsp)    # nl
    mov %r8,  32(%rsp)    # nm
    mov %r9,  40(%rsp)    # E

    # Load stack pointer arguments
    mov 192(%rsp), %rax   # A
    mov %rax, 48(%rsp)
    mov 200(%rsp), %rax   # B
    mov %rax, 56(%rsp)
    mov 208(%rsp), %rax   # F
    mov %rax, 64(%rsp)
    mov 216(%rsp), %rax   # C
    mov %rax, 72(%rsp)
    mov 224(%rsp), %rax   # D
    mov %rax, 80(%rsp)
    mov 232(%rsp), %rax   # G
    mov %rax, 88(%rsp)

    # 1) E = A * B   (ni x nj, k=nk)
    mov 0(%rsp), %rdi     # ni
    mov 8(%rsp), %rsi     # nj
    mov 16(%rsp), %rdx    # nk
    mov 48(%rsp), %rcx    # A
    mov 56(%rsp), %r8     # B
    mov 40(%rsp), %r9     # E
    call matmul

    # 2) F = C * D   (nj x nl, k=nm)
    mov 8(%rsp), %rdi     # nj
    mov 24(%rsp), %rsi    # nl
    mov 32(%rsp), %rdx    # nm
    mov 72(%rsp), %rcx    # C
    mov 80(%rsp), %r8     # D
    mov 64(%rsp), %r9     # F
    call matmul

    # 3) G = E * F   (ni x nl, k=nj)
    mov 0(%rsp), %rdi     # ni
    mov 24(%rsp), %rsi    # nl
    mov 8(%rsp), %rdx     # nj
    mov 40(%rsp), %rcx    # E
    mov 64(%rsp), %r8     # F
    mov 88(%rsp), %r9     # G
    call matmul

    # restore stack and registers
    add $136, %rsp        # remove 128 + 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
