.section .rodata
.LC_c1: .double 0.125
.LC_c2: .double -0.25

.text
.globl heat3d
.type heat3d, @function
heat3d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15          # tsteps
    movq %rsi, %rbx          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # B

    # Compute n_bytes = n * 8
    movq %rbx, %rax
    shlq $3, %rax
    movq %rax, %r14          # r14 = n_bytes

    # Compute n2_bytes = n * n * 8
    imulq %rbx, %rax         # n * n_bytes = n*n*8
    movq %rax, %r11          # r11 = n2_bytes

    # Load constants
    vmovsd .LC_c1(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0    # ymm0 = 0.125
    vmovsd .LC_c2(%rip), %xmm1
    vbroadcastsd %xmm1, %ymm1    # ymm1 = -0.25

.L_tsteps_loop:
    # B update: src=A(r12), dst=B(r13)
    movq %r12, %rdi
    movq %r13, %rsi
    call .L_update_kernel

    # A update: src=B(r13), dst=A(r12)
    movq %r13, %rdi
    movq %r12, %rsi
    call .L_update_kernel

    decq %r15
    jnz .L_tsteps_loop

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

# .L_update_kernel:
# Input: rdi = src base, rsi = dst base
# Uses: rbx = n, r14 = n_bytes, r11 = n2_bytes
#       ymm0 = c1, ymm1 = c2
# Must preserve rbx, r12, r13, r14, r15, rbp (callee-saved)
.L_update_kernel:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # src base
    movq %rsi, %r13          # dst base

    movl $1, %r15d           # i = 1
.L_i_loop:
    # Check i < n-1
    movl %ebx, %eax
    decl %eax                # n-1
    cmpl %eax, %r15d
    jge .L_i_end

    # Compute i * n2_bytes
    movq %r15, %rax
    imulq %r11, %rax         # i * n2_bytes
    movq %rax, %rbp          # save i_offset in rbp

    movl $1, %r10d           # j = 1
.L_j_loop:
    movl %ebx, %eax
    decl %eax                # n-1
    cmpl %eax, %r10d
    jge .L_j_end

    # Compute j * n_bytes
    movq %r10, %rax
    imulq %r14, %rax         # j * n_bytes
    addq %rbp, %rax          # + i_offset
    addq $8, %rax            # + k=1 offset (8 bytes)
    # Now rax = byte offset for [i][j][1]

    leaq (%r12,%rax), %r8    # src_ptr
    leaq (%r13,%rax), %r9    # dst_ptr

    # Vectorized k loop: process 4 doubles per iteration (AVX2)
    movl %ebx, %eax
    subl $2, %eax            # n-2
    movl %eax, %ecx          # ecx = n-2 (max k index)
    movl $1, %eax            # k = 1
.L_k_vec_loop:
    cmpl %ecx, %eax
    jg .L_k_vec_end

    # Load src[center] at k
    vmovupd (%r8), %ymm3

    # Load src[left] = k-1
    vmovupd -8(%r8), %ymm4
    # Load src[right] = k+1
    vmovupd 8(%r8), %ymm5

    # Load src[down] = j-1 (offset -n_bytes)
    leaq (%r8), %rdx
    subq %r14, %rdx
    vmovupd (%rdx), %ymm6

    # Load src[up] = j+1
    leaq (%r8), %rdx
    addq %r14, %rdx
    vmovupd (%rdx), %ymm7

    # Load src[back] = i-1 (offset -n2_bytes)
    leaq (%r8), %rdx
    subq %r11, %rdx
    vmovupd (%rdx), %ymm8

    # Load src[front] = i+1
    leaq (%r8), %rdx
    addq %r11, %rdx
    vmovupd (%rdx), %ymm9

    # Compute x-direction: c1*(left+right) + c2*center
    vaddpd %ymm4, %ymm5, %ymm10
    vmulpd %ymm0, %ymm10, %ymm10
    vmulpd %ymm1, %ymm3, %ymm11
    vaddpd %ymm11, %ymm10, %ymm10

    # Compute y-direction: c1*(down+up) + c2*center
    vaddpd %ymm6, %ymm7, %ymm11
    vmulpd %ymm0, %ymm11, %ymm11
    vaddpd %ymm11, %ymm10, %ymm10

    # Compute z-direction: c1*(back+front) + c2*center
    vaddpd %ymm8, %ymm9, %ymm11
    vmulpd %ymm0, %ymm11, %ymm11
    vaddpd %ymm11, %ymm10, %ymm10

    # Result = center + accumulated
    vaddpd %ymm3, %ymm10, %ymm10

    # Store to dst
    vmovupd %ymm10, (%r9)

    # Advance pointers by 32 bytes (4 doubles)
    addq $32, %r8
    addq $32, %r9
    addl $4, %eax
    jmp .L_k_vec_loop

.L_k_vec_end:
    # Scalar remainder loop for k
    movl %eax, %edx            # current k
.L_k_scalar_loop:
    cmpl %ecx, %edx
    jg .L_k_scalar_end

    # Load neighbors
    vmovsd (%r8), %xmm3        # center
    vmovsd -8(%r8), %xmm4      # left
    vmovsd 8(%r8), %xmm5       # right

    # down (j-1)
    leaq (%r8), %rdx
    subq %r14, %rdx
    vmovsd (%rdx), %xmm6
    # up (j+1)
    leaq (%r8), %rdx
    addq %r14, %rdx
    vmovsd (%rdx), %xmm7
    # back (i-1)
    leaq (%r8), %rdx
    subq %r11, %rdx
    vmovsd (%rdx), %xmm8
    # front (i+1)
    leaq (%r8), %rdx
    addq %r11, %rdx
    vmovsd (%rdx), %xmm9

    # Compute x
    vaddsd %xmm4, %xmm5, %xmm10
    vmulsd %xmm0, %xmm10, %xmm10
    vmulsd %xmm1, %xmm3, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    # Compute y
    vaddsd %xmm6, %xmm7, %xmm11
    vmulsd %xmm0, %xmm11, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    # Compute z
    vaddsd %xmm8, %xmm9, %xmm11
    vmulsd %xmm0, %xmm11, %xmm11
    vaddsd %xmm11, %xmm10, %xmm10
    # Result
    vaddsd %xmm3, %xmm10, %xmm10

    vmovsd %xmm10, (%r9)

    addq $8, %r8
    addq $8, %r9
    incl %edx
    jmp .L_k_scalar_loop

.L_k_scalar_end:
    incl %r10d
    jmp .L_j_loop

.L_j_end:
    incl %r15d
    jmp .L_i_loop

.L_i_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size heat3d, .-heat3d
