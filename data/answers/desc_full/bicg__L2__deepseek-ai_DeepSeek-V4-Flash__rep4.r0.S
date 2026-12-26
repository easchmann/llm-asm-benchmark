    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   stack: r = 8(%rbp)

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp

    # Load r from stack (after 6 pushes + rbp)
    mov 16(%rbp), %r15   # r pointer

    # Zero out s array (m elements)
    xor %eax, %eax
    mov %rdi, %rcx        # save m
    mov %rcx, %r12
    test %r12, %r12
    je .L_s_done
    xor %eax, %eax
    mov %rcx, %r8         # s pointer
    # Use vector stores for zeros
    mov %rcx, %r14
    shr $2, %r14
    jz .L_s_scalar
.L_s_vec:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    add $32, %r8
    dec %r14
    jnz .L_s_vec
    mov %rcx, %r14
    and $3, %r14
    jz .L_s_done
.L_s_scalar:
    vxorpd %xmm0, %xmm0, %xmm0
.L_s_loop:
    vmovsd %xmm0, (%r8)
    add $8, %r8
    dec %r14
    jnz .L_s_loop
.L_s_done:

    # Zero out q array (n elements)
    mov %rsi, %r13
    test %r13, %r13
    je .L_q_done
    mov %r13, %r8         # q pointer
    mov %r13, %r14
    shr $2, %r14
    jz .L_q_scalar
.L_q_vec:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    add $32, %r8
    dec %r14
    jnz .L_q_vec
    mov %r13, %r14
    and $3, %r14
    jz .L_q_done
.L_q_scalar:
    vxorpd %xmm0, %xmm0, %xmm0
.L_q_loop:
    vmovsd %xmm0, (%r8)
    add $8, %r8
    dec %r14
    jnz .L_q_loop
.L_q_done:

    # Compute q = A * p
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    # Use AVX2 with 4-wide dot products
    mov %rsi, %r10        # i loop counter (n)
    mov %r15, %r11        # A row pointer
    mov %r8, %r12         # q pointer

.L_q_row:
    test %r10, %r10
    je .L_q_end

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator

    mov %rdi, %rcx        # j loop counter (m)
    mov %r11, %r13        # A pointer for this row
    mov %r9, %r14         # p pointer

    # Process 4 elements at a time
    mov %rcx, %r15
    shr $2, %r15
    jz .L_q_j_scalar

.L_q_vec_j:
    vmovupd (%r14), %ymm1       # p[j..j+3]
    vmovupd (%r13), %ymm2       # A[i,j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    add $32, %r14
    add $32, %r13
    dec %r15
    jnz .L_q_vec_j

    # Handle remainder
    mov %rcx, %r15
    and $3, %r15
    jz .L_q_store

.L_q_j_scalar:
    vmovsd (%r14), %xmm1
    vmovsd (%r13), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    add $8, %r14
    add $8, %r13
    dec %r15
    jnz .L_q_j_scalar

.L_q_store:
    # Horizontal sum of ymm0 (4 doubles)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r12)

    add $8, %r12
    add $32, %r11        # advance A row by m*8 bytes
    dec %r10
    jmp .L_q_row

.L_q_end:

    # Compute s = A^T * r
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # Outer loop over j (columns), inner loop over i (rows)

    mov %rdi, %r10        # j loop counter (m)
    mov %r8, %r11         # s pointer (reuse)

.L_s_row:
    test %r10, %r10
    je .L_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator

    mov %rsi, %rcx        # i loop counter (n)
    mov %r15, %r13        # A pointer (start of column j)
    mov %r15, %r14        # r pointer

    # Process 4 elements at a time (rows i, i+1, i+2, i+3)
    mov %rcx, %r15
    shr $2, %r15
    jz .L_s_i_scalar

.L_s_vec_i:
    # Need to gather A[i*m + j] for consecutive i
    # Since stride is m doubles, scalar loads are needed
    # Use scalar loads and accumulate
    vmovsd (%r14), %xmm1       # r[i]
    vmovsd (%r13), %xmm2       # A[i*m + j]
    vfmadd231sd %xmm2, %xmm1, %xmm0

    add $8, %r13               # next i: A entry (stride m)
    add $8, %r14
    dec %r15
    jnz .L_s_vec_i

    # Scalar loop for remainder
    mov %rcx, %r15
    and $3, %r15
    jz .L_s_store

.L_s_i_scalar:
    vmovsd (%r14), %xmm1
    vmovsd (%r13), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    add $8, %r13
    add $8, %r14
    dec %r15
    jnz .L_s_i_scalar

.L_s_store:
    vmovsd %xmm0, (%r11)
    add $8, %r11
    add $8, %r15           # advance A base pointer by 1 element (for next column)
    dec %r10
    jmp .L_s_row

.L_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size bicg, .-bicg
