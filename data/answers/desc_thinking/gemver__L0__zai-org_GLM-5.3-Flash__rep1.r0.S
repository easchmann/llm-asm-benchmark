# gemver: Polybench-style gemver kernel.
# GNU assembler, AT&T syntax, x86-64 System V Linux.
# Uses AVX / AVX2 (FMA). No AVX-512, no external calls.

    .text
    .globl gemver
    .type gemver, @function

# Register map (permanent across kernels):
#   rbx  = n
#   rsi  = A base pointer
#   ymm14 = alpha (broadcast)
#   ymm15 = beta  (broadcast)
#
# Stack args after the 6 pushes (return addr at [rsp+48]):
#   w = [rsp+56], x = [rsp+64], y = [rsp+72], z = [rsp+80]

gemver:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd %xmm0, %ymm14          # alpha broadcast
    vbroadcastsd %xmm1, %ymm15          # beta broadcast
    mov     %rdi, %rbx                  # rbx = n
    # rsi = A

# ---------------------------------------------------------------------------
# Kernel 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#   r12 = u1, r13 = u2, r14 = v1, r15 = v2; rax = i
# ---------------------------------------------------------------------------
    mov     %rdx, %r12
    mov     %r8,  %r13
    mov     %rcx, %r14
    mov     %r9,  %r15
    xor     %eax, %eax                  # i = 0
.Lk1_i:
    vbroadcastsd (%r12,%rax,8), %ymm12  # ymm12 = u1[i]
    vbroadcastsd (%r13,%rax,8), %ymm13  # ymm13 = u2[i]

    mov     %rax, %rbp                  # rbp = A + i*n
    imul    %rbx, %rbp
    lea     (%rsi,%rbp,8), %rbp

    mov     %r14, %r10                  # r10 -> v1[j]
    mov     %r15, %r11                  # r11 -> v2[j]
    mov     %rbx, %rcx
    shr     $2, %rcx                    # number of 4-wide blocks
    jz      .Lk1_tail
.Lk1_vec:
    vmovupd (%r10), %ymm0               # v1[j..j+3]
    vmovupd (%r11), %ymm1               # v2[j..j+3]
    vmulpd  %ymm12, %ymm0, %ymm0        # u1[i]*v1[j..]
    vfmadd231pd %ymm13, %ymm1, %ymm0    # += u2[i]*v2[j..]
    vaddpd  (%rbp), %ymm0, %ymm0        # += A[i][j..]
    vmovupd %ymm0, (%rbp)
    add     $32, %r10
    add     $32, %r11
    add     $32, %rbp
    dec     %rcx
    jnz     .Lk1_vec
.Lk1_tail:
    mov     %rbx, %rcx
    and     $3, %rcx                    # remainder count
    jz      .Lk1_next
.Lk1_s:
    vmovsd  (%r10), %xmm0               # v1[j]
    vmulsd  %xmm12, %xmm0, %xmm0        # u1[i]*v1[j]
    vmovsd  (%r11), %xmm1               # v2[j]
    vfmadd231sd %xmm13, %xmm1, %xmm0    # += u2[i]*v2[j]
    vaddsd  (%rbp), %xmm0, %xmm0        # += A[i][j]
    vmovsd  %xmm0, (%rbp)
    add     $8,  %r10
    add     $8,  %r11
    add     $8,  %rbp
    dec     %rcx
    jnz     .Lk1_s
.Lk1_next:
    inc     %rax
    cmp     %rbx, %rax
    jb      .Lk1_i

# ---------------------------------------------------------------------------
# Kernel 2: x[i] += beta * A[j][i] * y[j]
# Reordered as (j outer, i inner) -- identical summation order per x[i]:
#   for j: x[0..n-1] += (beta*y[j]) * A[j][0..n-1]
# ---------------------------------------------------------------------------
    mov     72(%rsp), %r14              # r14 = y
    mov     64(%rsp), %r13              # r13 = x
    xor     %eax, %eax                  # j = 0
.Lk2_j:
    vmovsd  (%r14,%rax,8), %xmm0        # y[j]
    vmulsd  %xmm15, %xmm0, %xmm0        # beta * y[j]  (xmm15 lane0 = beta)
    vbroadcastsd %xmm0, %ymm0

    mov     %rax, %rbp                  # rbp = A + j*n
    imul    %rbx, %rbp
    lea     (%rsi,%rbp,8), %rbp

    mov     %r13, %rdx                  # rdx -> x[i]
    mov     %rbx, %rcx
    shr     $2, %rcx
    jz      .Lk2_tail
.Lk2_vec:
    vmovupd (%rdx), %ymm1               # x[i..i+3]
    vmovupd (%rbp), %ymm2               # A[j][i..i+3]
    vfmadd231pd %ymm0, %ymm2, %ymm1     # x += (beta*y[j]) * A[j][i..]
    vmovupd %ymm1, (%rdx)
    add     $32, %rdx
    add     $32, %rbp
    dec     %rcx
    jnz     .Lk2_vec
.Lk2_tail:
    mov     %rbx, %rcx
    and     $3, %rcx
    jz      .Lk2_next
.Lk2_s:
    vmovsd  (%rdx), %xmm1               # x[i]
    vmovsd  (%rbp), %xmm2               # A[j][i]
    vfmadd231sd %xmm0, %xmm2, %xmm1     # x += b * A[j][i]
    vmovsd  %xmm1, (%rdx)
    add     $8,  %rdx
    add     $8,  %rbp
    dec     %rcx
    jnz     .L2_s_fix                   # (placeholder fixed below)
.L2_s_fix:
    jmp     .Lk2_s_done
.Lk2_s_done:
    jmp     .Lk2_next
.Lk2_next:
    inc     %rax
    cmp     %rbx, %rax
    jb      .Lk2_j

# ---------------------------------------------------------------------------
# Kernel 3: x[i] += z[i]
# ---------------------------------------------------------------------------
    mov     64(%rsp), %r13              # r13 = x
    mov     80(%rsp), %r14              # r14 = z
    mov     %rbx, %rcx
    shr     $2, %rcx
    jz      .Lk3_tail
.Lk3_vec:
    vmovupd (%r13), %ymm0
    vaddpd  (%r14), %ymm0, %ymm0
    vmovupd %ymm0, (%r13)
    add     $32, %r13
    add     $32, %r14
    dec     %rcx
    jnz     .Lk3_vec
.Lk3_tail:
    mov     %rbx, %rcx
    and     $3, %rcx
    jz      .Lk3_done
.Lk3_s:
    vmovsd  (%r13), %xmm0
    vaddsd  (%r14), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)
    add     $8,  %r13
    add     $8,  %r14
    dec     %rcx
    jnz     .Lk3_s
.Lk3_done:

# ---------------------------------------------------------------------------
# Kernel 4: w[i] += alpha * sum_j A[i][j]*x[j]
#   r12 = w, r13 = x; ymm14 = alpha (broadcast)
# ---------------------------------------------------------------------------
    mov     56(%rsp), %r12              # r12 = w
    mov     64(%rsp), %r13              # r13 = x
    xor     %eax, %eax                  # i = 0
.Lk4_i:
    vxorpd  %ymm0, %ymm0, %ymm0         # vector accumulator
    vxorpd  %xmm9, %xmm9, %xmm9         # scalar tail accumulator

    mov     %rax, %rbp                  # rbp = A + i*n
    imul    %rbx, %rbp
    lea     (%rsi,%rbp,8), %rbp

    mov     %r13, %r11                  # r11 -> x[j]
    mov     %rbx, %rcx
    shr     $2, %rcx
    jz      .Lk4_tail
.Lk4_vec:
    vmovupd (%rbp), %ymm1               # A[i][j..j+3]
    vmovupd (%r11), %ymm2               # x[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0     # acc += A[i][j..]*x[j..]
    add     $32, %rbp
    add     $32, %r11
    dec     %rcx
    jnz     .Lk4_vec
.Lk4_tail:
    mov     %rbx, %rcx
    and     $3, %rcx
    jz      .Lk4_fin
.Lk4_s:
    vmovsd  (%rbp), %xmm1               # A[i][j]
    vmulsd  (%r11), %xmm1, %xmm1        # A[i][j]*x[j]
    vaddsd  %xmm1, %xmm9, %xmm9
    add     $8,  %rbp
    add     $8,  %r11
    dec     %rcx
    jnz     .Lk4_s
.Lk4_fin:
    # horizontal sum of 4 lanes
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm9, %xmm0, %xmm0         # add scalar tail sum
    vmulsd  %xmm14, %xmm0, %xmm0        # * alpha  (xmm14 lane0 = alpha)
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0 # + w[i]
    vmovsd  %xmm0, (%r12,%rax,8)        # store w[i]
    inc     %rax
    cmp     %rbx, %rax
    jb      .Lk4_i

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemver, .-gemver
