    .text
    .globl atax
    .type atax, @function
atax:
    push    %rbx
    mov     %rsi, %rbx
    and     $-4, %rbx            # n rounded down to a multiple of 4
    xor     %r10, %r10           # i
    mov     %rdx, %r11           # row pointer

# Phase 1: tmp[i] = dot(A[i,:], x)
.P1_row:
    cmp     %rdi, %r10
    jge     .P1_done
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rax, %rax
.P1_vec:
    cmp     %rbx, %rax
    jge     .P1_hsum
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rax
    jmp     .P1_vec
.P1_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.P1_tail:
    cmp     %rsi, %rax
    jge     .P1_store
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .P1_tail
.P1_store:
    vmovsd  %xmm0, (%r9,%r10,8)
    lea     (%r11,%rsi,8), %r11
    inc     %r10
    jmp     .P1_row

.P1_done:
    # zero y
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
.Z_loop:
    cmp     %rsi, %rax
    jge     .Z_done
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Z_loop
.Z_done:

# Phase 2: y += A[i,:] * tmp[i]
    xor     %r10, %r10
    mov     %rdx, %r11
.P2_row:
    cmp     %rdi, %r10
    jge     .P2_done
    vbroadcastsd (%r9,%r10,8), %ymm2
    xor     %rax, %rax
.P2_vec:
    cmp     %rbx, %rax
    jge     .P2_tail
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    add     $4, %rax
    jmp     .P2_vec
.P2_tail:
    cmp     %rsi, %rax
    jge     .P2_next
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    inc     %rax
    jmp     .P2_tail
.P2_next:
    lea     (%r11,%rsi,8), %r11
    inc     %r10
    jmp     .P2_row

.P2_done:
    vzeroupper
    pop     %rbx
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
