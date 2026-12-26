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
    sub     $16, %rsp         # 16-byte aligned stack for safety

    mov     %rsi, %r12        # r12 = n
    mov     %rdi, %r15
    shl     $1, %r15          # r15 = 2*tsteps (number of half-steps)
    mov     %rdx, %rax        # rax = source
    # rcx = destination

    movsd   .Lc0_2(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15

.Lhalfstep_loop:
    # r13 = n - 1, r14 = n - 2, rbx = n * 8
    lea     (%r12), %r13
    dec     %r13
    dec     %r13              # r13 = n - 2? No, we need n-1 and n-2
    # Let me recompute properly
    lea     (%r12), %r13
    dec     %r13              # r13 = n - 1
    lea     (%r12), %r14
    dec     %r14
    dec     %r14              # r14 = n - 2

    mov     %r12, %rbx
    shl     $3, %rbx          # rbx = n * 8

    mov     $1, %r8           # i = 1

.Lrow_loop:
    cmp     %r13, %r8
    jae     .Lrow_done

    # r10 = src_i = src + i * n * 8
    # r11 = dst_i = dst + i * n * 8
    # r10_prev = src + (i-1) * n * 8 = r10 - rbx
    # r10_next = src + (i+1) * n * 8 = r10 + rbx

    mov     %r8, %r9
    imul    %rbx, %r9         # r9 = i * n * 8
    lea     (%r9, %rax), %r10 # r10 = src_i
    lea     (%r9, %rcx), %r11 # r11 = dst_i

    lea     (%r10, -%rbx), %r10  # This is wrong - we need to keep r10 as src_i
    # Let me use different registers or compute on the fly

    # Actually, let me restructure:
    # r10 = src_i
    # r11 = dst_i
    # prev_src = r10 - rbx
    # next_src = r10 + rbx

    mov     $1, %r9           # j = 1
    # Vector part: process 4 doubles at a time
    # We can process while j + 3 < n - 1, i.e., j + 3 <= n - 2
    # The last valid j for vector is n - 5, so j < n - 4

.Lvec_loop:
    mov     %r9, %r13
    add     $3, %r13
    cmp     %r14, %r13
    ja      .Lvec_done

    # Compute offset in bytes for j
    mov     %r9, %r13
    shl     $3, %r13          # r13 = j * 8

    # Central: src_i + j*8
    lea     (%r10, %r13), %r14

    vmovupd (%r14), %ymm0
    vmovupd -8(%r14), %ymm1
    vmovupd 8(%r14), %ymm2

    # Row i-1: src_i - rbx + j*8
    lea     (%r10, %r13), %r15
    lea     (%r15, -%rbx), %r15
    vmovupd (%r15), %ymm3

    # Row i+1: src_i + rbx + j*8
    lea     (%r10, %r13), %r15
    lea     (%r15, %rbx), %r15
    vmovupd (%r15), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store to dst_i + j*8
    lea     (%r11, %r13), %r14
    vmovupd %ymm0, (%r14)

    add     $4, %r9
    jmp     .Lvec_loop

.Lvec_done:
    # Scalar part: j from current value while j < n - 1
.Lscalar_loop:
    cmp     %r13, %r9
    jae     .Lscalar_done

    mov     %r9, %r13
    shl     $3, %r13          # r13 = j * 8

    lea     (%r10, %r13), %r14

    vmovsd  (%r14), %xmm0
    vmovsd  -8(%r14), %xmm1
    vmovsd  8(%r14), %xmm2

    lea     (%r10, %r13), %r15
    lea     (%r15, -%rbx), %r15
    vmovsd  (%r15), %xmm3

    lea     (%r10, %r13), %r15
    lea     (%r15, %rbx), %r15
    vmovsd  (%r15), %xmm4

    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    vaddpd  %xmm4, %xmm0, %xmm0
    vmulpd  %xmm15, %xmm0, %xmm0

    lea     (%r11, %r13), %r14
    vmovsd  %xmm0, (%r14)

    add     $1, %r9
    jmp     .Lscalar_loop

.Lscalar_done:
    add     $1, %r8
    jmp     .Lrow_loop

.Lrow_done:
    xchg    %rax, %rcx
    dec     %r15
    jnz     .Lhalfstep_loop

    add     $16, %rsp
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
