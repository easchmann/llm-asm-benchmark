.section .text
.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    # Align stack to 16 bytes (6 pushes = 48 bytes, +8 = 56 ≡ 8 mod 16 → need 8 more)
    sub $8, %rsp

    # Save integer/register arguments
    mov %rdi, %rbx          # n
    mov %rsi, %r12          # A
    mov %rdx, %r13          # u1
    mov %rcx, %r14          # v1
    mov %r8, %r15           # u2
    mov %r9, %r10           # v2

    # Load stack arguments (offsets adjusted for 8-byte alignment padding)
    mov 64(%rsp), %r11      # w
    mov 72(%rsp), %r8       # x
    mov 80(%rsp), %r9       # y
    mov 88(%rsp), %rdi      # z

    # Save alpha, beta to preserved XMM registers (XMM8, XMM9)
    vmovapd %xmm0, %xmm8    # alpha
    vmovapd %xmm1, %xmm9    # beta

    # Compute row_stride = n*8 and n4 = n & -4
    lea (,%rbx,8), %rdx     # row_stride
    mov %rbx, %rbp
    and $-4, %rbp           # n4

    # ============================================================
    # Step 1: A += u1*v1^T + u2*v2^T
    # ============================================================
    xor %rcx, %rcx          # i = 0
    mov %r12, %rsi          # row_ptr = A
.L_step1_outer:
    # Load u1[i], u2[i] and broadcast
    vmovsd (%r13,%rcx,8), %xmm0
    vmovsd (%r15,%rcx,8), %xmm1
    vbroadcastsd %xmm0, %ymm2   # ymm2 = u1[i]
    vbroadcastsd %xmm1, %ymm3   # ymm3 = u2[i]

    # Vectorized inner loop over j
    xor %rax, %rax          # j = 0
.L_step1_vec:
    vmovupd (%r14,%rax,8), %ymm4   # v1[j:j+4]
    vmovupd (%r10,%rax,8), %ymm5   # v2[j:j+4]
    vmulpd %ymm2, %ymm4, %ymm6     # ymm6 = u1[i] * v1
    vfmadd231pd %ymm3, %ymm5, %ymm6 # ymm6 += u2[i] * v2
    vmovupd (%rsi,%rax,8), %ymm7   # A[i][j:j+4]
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rsi,%rax,8)   # store back
    add $4, %rax
    cmp %rbp, %rax
    jne .L_step1_vec

    # Scalar remainder for j
    mov %rbp, %rax
.L_step1_scalar:
    cmp %rbx, %rax
    jge .L_step1_outer_next
    vmovsd (%r14,%rax,8), %xmm4
    vmovsd (%r10,%rax,8), %xmm5
    vmulsd %xmm0, %xmm4, %xmm4
    vfmadd231sd %xmm1, %xmm5, %xmm4
    vmovsd (%rsi,%rax,8), %xmm7
    vaddsd %xmm4, %xmm7, %xmm7
    vmovsd %xmm7, (%rsi,%rax,8)
    add $1, %rax
    jmp .L_step1_scalar

.L_step1_outer_next:
    add %rdx, %rsi          # row_ptr += row_stride
    inc %rcx
    cmp %rbx, %rcx
    jne .L_step1_outer

    # ============================================================
    # Step 2: x += beta * A^T * y
    # ============================================================
    xor %rcx, %rcx          # j = 0
    mov %r12, %rsi          # row_ptr = A
.L_step2_outer:
    vmovsd (%r9,%rcx,8), %xmm0      # y[j]
    vmulsd %xmm9, %xmm0, %xmm0      # factor = beta * y[j] (xmm9 = beta)
    vbroadcastsd %xmm0, %ymm2       # broadcast factor

    xor %rax, %rax          # i = 0
.L_step2_vec:
    vmovupd (%rsi,%rax,8), %ymm4   # A[j][i:i+4]
    vmovupd (%r8,%rax,8), %ymm5    # x[i:i+4]
    vfmadd231pd %ymm2, %ymm4, %ymm5 # x += factor * A
    vmovupd %ymm5, (%r8,%rax,8)
    add $4, %rax
    cmp %rbp, %rax
    jne .L_step2_vec

    # Scalar remainder for i
    mov %rbp, %rax
.L_step2_scalar:
    cmp %rbx, %rax
    jge .L_step2_outer_next
    vmovsd (%rsi,%rax,8), %xmm4
    vmovsd (%r8,%rax,8), %xmm5
    vfmadd231sd %xmm2, %xmm4, %xmm5
    vmovsd %xmm5, (%r8,%rax,8)
    add $1, %rax
    jmp .L_step2_scalar

.L_step2_outer_next:
    add %rdx, %rsi
    inc %rcx
    cmp %rbx, %rcx
    jne .L_step2_outer

    # ============================================================
    # Step 3: x += z
    # ============================================================
    xor %rax, %rax
.L_step3_vec:
    cmp %rbp, %rax
    jge .L_step3_scalar
    vmovupd (%r8,%rax,8), %ymm0
    vmovupd (%rdi,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    add $4, %rax
    jmp .L_step3_vec

.L_step3_scalar:
    cmp %rbx, %rax
    jge .L_step3_done
    vmovsd (%r8,%rax,8), %xmm0
    vmovsd (%rdi,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%rax,8)
    add $1, %rax
    jmp .L_step3_scalar

.L_step3_done:

    # ============================================================
    # Step 4: w += alpha * A * x
    # ============================================================
    xor %rcx, %rcx          # i = 0
    mov %r12, %rsi          # row_ptr = A
.L_step4_outer:
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator

    # Vectorized dot product for j = 0 .. n4-1
    xor %rax, %rax
.L_step4_vec:
    vmovupd (%rsi,%rax,8), %ymm4   # A[i][j:j+4]
    vmovupd (%r8,%rax,8), %ymm5    # x[j:j+4]
    vfmadd231pd %ymm4, %ymm5, %ymm0 # acc += A * x
    add $4, %rax
    cmp %rbp, %rax
    jne .L_step4_vec

    # Horizontal sum of vector accumulator -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Scalar remainder for j = n4 .. n-1
    vxorpd %xmm1, %xmm1, %xmm1   # scalar remainder sum
    mov %rbp, %rax
.L_step4_scalar:
    cmp %rbx, %rax
    jge .L_step4_add_rem
    vmovsd (%rsi,%rax,8), %xmm4
    vmovsd (%r8,%rax,8), %xmm5
    vmulsd %xmm4, %xmm5, %xmm4
    vaddsd %xmm4, %xmm1, %xmm1
    add $1, %rax
    jmp .L_step4_scalar

.L_step4_add_rem:
    vaddsd %xmm1, %xmm0, %xmm0   # total dot product

    # Multiply by alpha (xmm8)
    vmulsd %xmm8, %xmm0, %xmm0

    # w[i] += alpha * dot
    vmovsd (%r11,%rcx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rcx,8)

    # Next row
    add %rdx, %rsi
    inc %rcx
    cmp %rbx, %rcx
    jne .L_step4_outer

    # ============================================================
    # Epilogue
    # ============================================================
    vzeroupper
    add $8, %rsp          # remove alignment padding
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size gemver, .-gemver
