.section .text
.globl mvt
.type mvt, @function
mvt:
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Move arguments to callee-saved registers
    mov %rdi, %rbx        # n
    mov %rsi, %r12        # x1
    mov %rdx, %r13        # x2
    mov %rcx, %r14        # y_1
    mov %r8,  %r15        # y_2
    mov %r9,  %rbp        # A

    # Precompute n*8 for row stride
    lea (,%rbx,8), %r10   # r10 = n * 8

    ################################################################
    # First loop: x1 += A * y_1
    ################################################################
    mov %rbp, %rdi        # row_ptr = A (start of first row)
    xor %rax, %rax        # i = 0
.Loop_i:
    cmp %rbx, %rax
    jge .Loop_i_end

    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator (4 doubles)
    xor %rcx, %rcx        # j = 0
    mov %rbx, %r11
    and $~3, %r11         # r11 = n4 = n & ~3 (largest multiple of 4 <= n)

    # Vectorized inner loop (step 4)
.Lvec_j1:
    cmp %r11, %rcx
    jge .Lscalar_j1
    vmovupd (%r14,%rcx,8), %ymm1      # load y_1[j..j+3]
    vmovupd (%rdi,%rcx,8), %ymm2      # load A[i,j..j+3]
    vmulpd %ymm1, %ymm2, %ymm1        # multiply
    vaddpd %ymm1, %ymm0, %ymm0        # accumulate
    add $4, %rcx
    jmp .Lvec_j1

    # Horizontal sum of vector accumulator
.Lscalar_j1:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0       # low 64 bits of xmm0 = sum of vector part

    # Scalar remainder loop
.Lscalar_loop1:
    cmp %rbx, %rcx
    jge .Ladd_to_x1
    vmovsd (%r14,%rcx,8), %xmm1
    vmovsd (%rdi,%rcx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rcx
    jmp .Lscalar_loop1

    # Add accumulated sum to x1[i]
.Ladd_to_x1:
    vmovsd (%r12,%rax,8), %xmm1       # load x1[i]
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r12,%rax,8)       # store back

    inc %rax
    add %r10, %rdi                    # row_ptr += n*8
    jmp .Loop_i
.Loop_i_end:

    ################################################################
    # Second loop: x2 += A^T * y_2
    ################################################################
    mov %rbp, %rdi        # row_ptr = A (start of first row)
    xor %rax, %rax        # j = 0
.Loop_j2:
    cmp %rbx, %rax
    jge .Loop_j2_end

    # Broadcast y_2[j] to all 4 lanes of ymm3
    vbroadcastsd (%r15,%rax,8), %ymm3

    xor %rcx, %rcx        # i = 0
    mov %rbx, %r11
    and $~3, %r11         # n4
    # Vectorized inner loop over i (step 4)
.Lvec_i2:
    cmp %r11, %rcx
    jge .Lscalar_i2
    vmovupd (%rdi,%rcx,8), %ymm0      # load A[j, i..i+3]
    vmovupd (%r13,%rcx,8), %ymm1      # load x2[i..i+3]
    vmulpd %ymm3, %ymm0, %ymm0        # ymm0 = y_2[j] * A[j, i..i+3]
    vaddpd %ymm0, %ymm1, %ymm1        # x2 += ...
    vmovupd %ymm1, (%r13,%rcx,8)      # store back
    add $4, %rcx
    jmp .Lvec_i2

    # Scalar remainder loop
.Lscalar_i2:
    cmp %rbx, %rcx
    jge .Lnext_j2
    vmovsd (%rdi,%rcx,8), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0        # xmm3 low 64 bits = y_2[j]
    vaddsd (%r13,%rcx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rcx,8)
    inc %rcx
    jmp .Lscalar_i2

.Lnext_j2:
    inc %rax
    add %r10, %rdi                    # row_ptr += n*8
    jmp .Loop_j2
.Loop_j2_end:

    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mvt, .-mvt
