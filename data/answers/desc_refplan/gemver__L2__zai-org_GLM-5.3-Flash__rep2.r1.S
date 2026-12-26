# gemver: A += u1 v1^T + u2 v2^T; x += beta * A^T y + z; w += alpha * A x
# GNU assembler, AT&T syntax, System V AMD64.
# Uses AVX/FMA 256-bit; no AVX-512; no external calls.

    .text
    .globl gemver
    .type  gemver, @function
gemver:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Stack on entry: 8(%rsp)=w, 16(%rsp)=x, 24(%rsp)=y, 32(%rsp)=z
    # After 5 pushes (40 bytes): 48, 56, 64, 72
    mov  48(%rsp), %r10          # r10 = w
    mov  56(%rsp), %r11          # r11 = x
    mov  64(%rsp), %rbx          # rbx = y
    mov  72(%rsp), %r12          # r12 = z
    mov  %rdi, %r15              # r15 = n & -4 (vector trip count)
    and  $-4, %r15
    # rdi keeps n throughout; rsi = A; rdx = u1; rcx = v1;
    # r8 = u2; r9 = v2; xmm0 = alpha; xmm1 = beta.
    vbroadcastsd %xmm1, %ymm1    # ymm1 = beta in all lanes

# ------------------------------------------------------------------
# Step 1: for each row i: A[i][j] = (A[i][j] + u1[i]*v1[j]) + u2[i]*v2[j]
# ------------------------------------------------------------------
    mov  %rsi, %r13              # r13 = current row of A
    xor  %r14d, %r14d            # r14 = i
.L1row:
    vbroadcastsd (%rdx,%r14,8), %ymm5   # u1[i]
    vbroadcastsd (%r8,%r14,8),  %ymm6   # u2[i]
    xor  %eax, %eax              # rax = j
    test %r15, %r15
    je   .L1tail
.L1vec:
    vmovupd (%r13,%rax,8), %ymm2        # A[i][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm3        # v1[j..j+3]
    vmovupd (%r9,%rax,8),  %ymm4        # v2[j..j+3]
    vfmadd231pd %ymm3, %ymm5, %ymm2     # A + u1[i]*v1[j]
    vfmadd231pd %ymm4, %ymm6, %ymm2     # ... + u2[i]*v2[j]
    vmovupd %ymm2, (%r13,%rax,8)
    add  $4, %rax
    cmp  %r15, %rax              # rax - r15
    jb   .L1vec                 # loop while rax < r15
.L1tail:
    cmp  %rax, %rdi              # rdi - rax
    jbe  .L1next                # skip tail if rdi <= rax (nothing left)
.L1st:
    vmovsd (%r13,%rax,8), %xmm2         # A[i][j]
    vmulsd (%rcx,%rax,8), %xmm5, %xmm3  # u1[i]*v1[j]
    vmulsd (%r9,%rax,8),  %xmm6, %xmm4  # u2[i]*v2[j]
    vaddsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rax,8)
    inc  %rax
    cmp  %rdi, %rax              # rax - rdi
    jb   .L1st                  # loop while rax < rdi
.L1next:
    lea  (%r13,%rdi,8), %r13            # advance to next row
    inc  %r14
    cmp  %rdi, %r14              # r14 - rdi
    jb   .L1row                 # loop while r14 < rdi

# ------------------------------------------------------------------
# Step 2: for each row r: x[c] += (beta*y[r]) * A[r][c]
# ------------------------------------------------------------------
    mov  %rsi, %r13
    xor  %r14d, %r14d            # r14 = r
.L2row:
    vbroadcastsd (%rbx,%r14,8), %ymm5   # y[r]
    vmulpd %ymm1, %ymm5, %ymm5          # beta * y[r] in all lanes
    xor  %eax, %eax              # rax = c
    test %r15, %r15
    je   .L2tail
.L2vec:
    vmovupd (%r13,%rax,8), %ymm2        # A[r][c..c+3]
    vmovupd (%r11,%rax,8), %ymm3        # x[c..c+3]
    vfmadd231pd %ymm2, %ymm5, %ymm3     # x += A * (beta*y[r])
    vmovupd %ymm3, (%r11,%rax,8)
    add  $4, %rax
    cmp  %r15, %rax
    jb   .L2vec
.L2tail:
    cmp  %rax, %rdi              # rdi - rax
    jbe  .L2next                # skip tail if rdi <= rax
.L2st:
    vmovsd (%r11,%rax,8), %xmm2         # x[c]
    vfmadd231sd (%r13,%rax,8), %xmm5, %xmm2   # x[c] += (beta*y[r])*A[r][c]
    vmovsd %xmm2, (%r11,%rax,8)
    inc  %rax
    cmp  %rdi, %rax              # rax - rdi
    jb   .L2st                  # loop while rax < rdi
.L2next:
    lea  (%r13,%rdi,8), %r13
    inc  %r14
    cmp  %rdi, %r14
    jb   .L2row

# ------------------------------------------------------------------
# Step 3: x[c] += z[c]
# ------------------------------------------------------------------
    xor  %eax, %eax
    test %r15, %r15
    je   .L3tail
.L3vec:
    vmovupd (%r11,%rax,8), %ymm2
    vaddpd  (%r12,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    add  $4, %rax
    cmp  %r15, %rax
    jb   .L3vec
.L3tail:
    cmp  %rax, %rdi              # rdi - rax
    jbe  .L3done                # skip tail if rdi <= rax
.L3st:
    vmovsd (%r11,%rax,8), %xmm2
    vaddsd (%r12,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rax,8)
    inc  %rax
    cmp  %rdi, %rax              # rax - rdi
    jb   .L3st                  # loop while rax < rdi
.L3done:

# ------------------------------------------------------------------
# Step 4: for each row i: w[i] += alpha * dot(A row i, x)
# ------------------------------------------------------------------
    mov  %rsi, %r13
    xor  %r14d, %r14d            # r14 = i
.L4row:
    vxorpd %ymm4, %ymm4, %ymm4   # vector accumulator
    vxorpd %xmm7, %xmm7, %xmm7   # scalar tail accumulator
    xor  %eax, %eax              # rax = c
    test %r15, %r15
    je   .L4tail
.L4vec:
    vmovupd (%r13,%rax,8), %ymm2        # A[i][c..c+3]
    vmovupd (%r11,%rax,8), %ymm3        # x[c..c+3]
    vfmadd231pd %ymm3, %ymm2, %ymm4     # acc += A * x
    add  $4, %rax
    cmp  %r15, %rax
    jb   .L4vec
.L4tail:
    cmp  %rax, %rdi              # rdi - rax
    jbe  .L4dot                 # skip tail if rdi <= rax
.L4st:
    vmovsd (%r13,%rax,8), %xmm5         # A[i][c]
    vmovsd (%r11,%rax,8), %xmm6         # x[c]
    vfmadd231sd %xmm6, %xmm5, %xmm7     # acc += A*x
    inc  %rax
    cmp  %rdi, %rax              # rax - rdi
    jb   .L4st                  # loop while rax < rdi
.L4dot:
    vextractf128 $1, %ymm4, %xmm5       # high two lanes
    vaddpd %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5       # broadcast lane 1
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm7, %xmm4, %xmm4          # xmm4 = full dot product
    vmovsd (%r10,%r14,8), %xmm6         # w[i]
    vfmadd231sd %xmm4, %xmm0, %xmm6     # w[i] += alpha * dot
    vmovsd %xmm6, (%r10,%r14,8)
    lea  (%r13,%rdi,8), %r13
    inc  %r14
    cmp  %rdi, %r14
    jb   .L4row

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size gemver, . - gemver
