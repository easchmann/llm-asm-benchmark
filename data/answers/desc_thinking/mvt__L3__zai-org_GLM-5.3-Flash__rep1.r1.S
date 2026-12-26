    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r14              # r14 = n
    mov     %r14, %r13
    shl     $3, %r13                # r13 = 8*n (row stride of A in bytes)
    mov     %r14, %r15
    and     $-4, %r15               # r15 = n & ~3 : elements handled by SIMD

# ------------------------------------------------------------------
# Part 1: x1[i] += A[i,:] . y_1    (dot product over each contiguous row)
# ------------------------------------------------------------------
    xor     %r10d, %r10d            # i = 0
    mov     %r9, %r11               # r11 = &A[i*n] (row pointer)
.L1_i:
    cmp     %r14, %r10
    jae     .L1_done

    vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane vector accumulator
    xor     %eax, %eax              # j = 0
.L1_v:
    cmp     %r15, %rax              # top-tested: zero iterations if r15 == 0
    jae     .L1_vend
    vmovupd (%r11,%rax,8), %ymm1    # A[i*n + j .. j+3]
    vmovupd (%rcx,%rax,8), %ymm2    # y_1[j .. j+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    jmp     .L1_v
.L1_vend:
    vxorpd  %xmm3, %xmm3, %xmm3     # scalar accumulator for remainder
    mov     %r15, %rax
.L1_t:
    cmp     %r14, %rax              # top-tested: zero iterations if r15 == n
    jae     .L1_tend
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    inc     %rax
    jmp     .L1_t
.L1_tend:
    # horizontal sum: xmm0 = [s0 | s1 | s2 | s3]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2 | s3]
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [s0+s2 | s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm1     # xmm1 low lane = (s0+s2)+(s1+s3)
    vaddsd  %xmm3, %xmm1, %xmm1     # + scalar remainder
    vaddsd  (%rsi,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r10,8)    # x1[i] += dot(A[i,:], y_1)

    add     %r13, %r11
    inc     %r10
    jmp     .L1_i
.L1_done:

# ------------------------------------------------------------------
# Part 2: x2[i] += A[j*n + i] * y_2[j]
#   For each j, scale row j of A by y_2[j] and add into x2.
#   This gives fully vectorized (contiguous) access to A despite the
#   transpose.
# ------------------------------------------------------------------
    xor     %ebx, %ebx              # j = 0
    mov     %r9, %rbp               # rbp = &A[j*n] (row pointer)
.L2_j:
    cmp     %r14, %rbx
    jae     .L2_done

    vbroadcastsd (%r8,%rbx,8), %ymm0 # y_2[j] in all lanes
    xor     %eax, %eax              # i = 0
.L2_v:
    cmp     %r15, %rax              # top-tested: zero iterations if r15 == 0
    jae     .L2_vend
    vmovupd (%rdx,%rax,8), %ymm1    # x2[i .. i+3]
    vmovupd (%rbp,%rax,8), %ymm2    # A[j*n + i .. i+3]
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rax,8)
    add     $4, %rax
    jmp     .L2_v
.L2_vend:
    mov     %r15, %rax
.L2_t:
    cmp     %r14, %rax              # top-tested: zero iterations if r15 == n
    jae     .L2_tend
    vmovsd  (%rbp,%rax,8), %xmm1    # A[j*n + i]
    vmulsd  (%r8,%rbx,8), %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)    # x2[i] += A[j*n+i] * y_2[j]
    inc     %rax
    jmp     .L2_t
.L2_tend:
    add     %r13, %rbp
    inc     %rbx
    jmp     .L2_j
.L2_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mvt, .-mvt
