    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %r10
    push    %r11

    mov     %rsi, %r12         # r12 = n
    mov     %rdi, %r15
    shl     $1, %r15           # r15 = 2*tsteps
    movsd   .Lc0_2(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15
    mov     %rdx, %rax         # rax = src
    # rcx = dst

.Lhalfstep_loop:
    lea     (%r12, -1), %r13   # n-1
    lea     (%r12, -2), %r14   # n-2
    mov     %r12, %rbx
    shl     $3, %rbx           # n*8

    mov     $1, %r8            # i = 1

.Lrow_loop:
    cmp     %r13, %r8
    jae     .Lrow_done

    # r9 = i * n * 8
    mov     %r8, %r9
    imul    %rbx, %r9
    lea     (%r9, %rax), %r10  # src_i
    lea     (%r9, %rcx), %r11  # dst_i

    mov     $1, %r8            # j = 1

.Lvec_loop:
    lea     (%r8, 3), %r9
    cmp     %r14, %r9
    ja      .Lvec_done

    # r9 = j*8
    mov     %r8, %r9
    shl     $3, %r9
    # rax = r10 + r9
    lea     (%r10, %r9), %rax
    # Save rax in r13 temporarily? No, r13 = n-1.
    # Let me use r14... no, r14 = n-2.
    # I'll just recompute n-1 and n-2 after.
    # Actually, I can save rax in r13 and recompute n-1 later if needed.
    # But I need r13 and r14 for comparisons.
    
    # Let me save the central address in r13 (overwriting n-1, but I can recompute).
    mov     %rax, %r13
    
    vmovupd (%r13), %ymm0
    vmovupd -8(%r13), %ymm1
    vmovupd 8(%r13), %ymm2
    lea     (%r13, -%rbx), %r14
    vmovupd (%r14), %ymm3
    lea     (%r13, %rbx), %r14
    vmovupd (%r14), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %r9)

    add     $4, %r8
    jmp     .Lvec_loop

.Lvec_done:
.Lscalar_loop:
    cmp     %r14, %r8
    ja      .Lscalar_done

    mov     %r8, %r9
    shl     $3, %r9
    lea     (%r10, %r9), %rax
    mov     %rax, %r13

    vmovsd  (%r13), %xmm0
    vmovsd  -8(%r13), %xmm1
    vmovsd  8(%r13), %xmm2
    lea     (%r13, -%rbx), %r14
    vmovsd  (%r14), %xmm3
    lea     (%r13, %rbx), %r14
    vmovsd  (%r14), %xmm4

    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    vaddpd  %xmm4, %xmm0, %xmm0
    vmulpd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11, %r9)

    add     $1, %r8
    jmp     .Lscalar_loop

.Lscalar_done:
    add     $1, %r8
    jmp     .Lrow_loop

.Lrow_done:
    xchg    %rax, %rcx
    dec     %r15
    jnz     .Lhalfstep_loop

    pop     %r11
    pop     %r10
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret

    .section .rodata
    .align 8
.Lc0_2:
    .double 0.2
    .size jacobi2d, .-jacobi2d
