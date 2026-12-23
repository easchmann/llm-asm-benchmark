    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8  = q
    # r9  = p
    # 8(%rsp) = r

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # m
    mov     %rsi, %r12              # n
    mov     %rdx, %r13              # A
    mov     %rcx, %r14              # s
    mov     %r8,  %r15              # q
    mov     %r9,  %r8               # p
    mov     48(%rsp), %r9           # r (after 5 pushes, offset 40+8=48)

    # Clear s
    xor     %eax, %eax
    mov     %rbx, %rcx
    and     $-4, %rcx
    vxorps  %ymm0, %ymm0, %ymm0
clear_vec:
    cmp     %rcx, %rax
    jge     clear_scalar_start
    vmovupd %ymm0, (%r14, %rax, 8)
    add     $4, %rax
    jmp     clear_vec

clear_scalar_start:
clear_scalar:
    cmp     %rbx, %rax
    jge     clear_done
    movq    $0, (%r14, %rax, 8)
    inc     %rax
    jmp     clear_scalar
clear_done:

    # Main row loop
    xor     %r11d, %r11d            # i = 0
    mov     %r13, %rdx              # row pointer
row_loop:
    cmp     %r12, %r11
    jge     done

    vxorps  %ymm2, %ymm2, %ymm2      # dot accumulator (4 doubles)
    vmovsd  (%r9, %r11, 8), %xmm3    # r[i]

    # Vector part
    xor     %eax, %eax
    mov     %rbx, %rcx
    and     $-4, %rcx
vec_loop:
    cmp     %rcx, %rax
    jge     vec_done
    vmovupd (%rdx, %rax, 8), %ymm4       # A[i][j..j+3]
    vmovupd (%r8, %rax, 8), %ymm5        # p[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm5          # A*p
    vaddpd  %ymm5, %ymm2, %ymm2          # accumulate

    vbroadcastsd %xmm3, %ymm6
    vmulpd  %ymm6, %ymm4, %ymm7          # A * r[i]
    vmovupd (%r14, %rax, 8), %ymm8
    vaddpd  %ymm7, %ymm8, %ymm8
    vmovupd %ymm8, (%r14, %rax, 8)

    add     $4, %rax
    jmp     vec_loop
vec_done:

    # Reduce ymm2 to scalar sum
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Scalar tail
    mov     %rcx, %rax
scalar_loop:
    cmp     %rbx, %rax
    jge     row_done
    vmovsd  (%rdx, %rax, 8), %xmm4       # A[i][j]
    vmovsd  (%r8, %rax, 8), %xmm5        # p[j]
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%r14, %rax, 8), %xmm6       # s[j]
    vmulsd  %xmm3, %xmm4, %xmm5          # A * r[i] (xmm3 still contains r[i] broadcast?)
    # Wait, xmm3 was overwritten in the reduction above. Need to reload r[i].
    # Let's fix: after reduction, xmm2 = sum, but xmm3 is no longer r[i].
    # Better to keep r[i] in a different register or reload it.
    # I'll use %xmm9 to keep r[i] broadcast for scalar part.
    # Actually, let me restructure: keep r[i] in xmm3 and use xmm10 for reduction.
    # To avoid complexity, let me just reload r[i] here:
    vmovsd  (%r9, %r11, 8), %xmm9        # reload r[i]
    vmulsd  %xmm9, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r14, %rax, 8)
    inc     %rax
    jmp     scalar_loop

row_done:
    vmovsd  %xmm2, (%r15, %r11, 8)       # store q[i]

    lea     (%rdx, %rbx, 8), %rdx
    inc     %r11
    jmp     row_loop

done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size bicg, .-bicg
