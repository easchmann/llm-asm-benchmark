.globl atax
.text
.type atax, @function
.size atax, .-atax

atax:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp            # 16-byte stack alignment

    # Save arguments
    mov %rdi, %r12          # r12 = m
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A (row pointer, advances)
    mov %rcx, %r15          # r15 = x
    mov %r8,  %rbx          # rbx  = y
    mov %r9,  %r10          # r10  = tmp

    # Row stride in bytes
    mov %r13, %r11
    shl $3, %r11            # r11 = n * 8

    # === Zero y[0..n-1] ===
    mov %rbx, %rax          # rax = y pointer
    mov %r13, %rcx
    shr $3, %rcx            # rcx = n/8
    mov %r13, %r8
    and $7, %r8             # r8  = n%8
    vxorpd %ymm0, %ymm0, %ymm0

    test %rcx, %rcx
    jz  .Lzy_tail
.Lzy_main:
    vmovupd %ymm0, (%rax)
    vmovupd %ymm0, 32(%rax)
    add $64, %rax
    dec %rcx
    jnz .Lzy_main
.Lzy_tail:
    test %r8, %r8
    jz  .Louter
.Lzy_tail_loop:
    vmovsd %xmm0, (%rax)
    add $8, %rax
    dec %r8
    jnz .Lzy_tail_loop

    # === Outer loop: for i = 0..m-1 ===
.Louter:
    # --- Dot product: dot = sum(A[i,j] * x[j]) ---
    mov %r14, %rax          # rax = A row pointer
    mov %r15, %rcx          # rcx = x pointer
    mov %r13, %r8
    shr $2, %r8             # r8 = n/4
    mov %r13, %r9
    and $3, %r9             # r9 = n%4

    vxorpd %xmm0, %xmm0, %xmm0
    vxorpd %xmm1, %xmm1, %xmm1

    test %r8, %r8
    jz  .Ldp_tail
.Ldp:
    vmovupd (%rax), %xmm2
    vmovupd (%rcx), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0

    vmovupd 16(%rax), %xmm2
    vmovupd 16(%rcx), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1

    add $32, %rax
    add $32, %rcx
    dec %r8
    jnz .Ldp

    # Reduce two 128-bit accumulators to scalar
    vaddpd %xmm1, %xmm0, %xmm0        # xmm0 = [s0, s1]
    vpermilpd $1, %xmm0, %xmm1        # xmm1 = [s1, s0]
    vaddsd %xmm1, %xmm0, %xmm0        # xmm0[0] = s0 + s1

.Ldp_tail:
    test %r9, %r9
    jz  .Lstore_tmp
.Ldp_tail_loop:
    vmovsd (%rax), %xmm2
    vmovsd (%rcx), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add $8, %rax
    add $8, %rcx
    dec %r9
    jnz .Ldp_tail_loop

.Lstore_tmp:
    # Store tmp[i] = dot
    movsd %xmm0, (%r10)

    # --- y[j] += A[i,j] * dot ---
    vbroadcastsd %xmm0, %ymm1         # ymm1 = [dot, dot, dot, dot]

    mov %r14, %rax          # rax = A row pointer (reset)
    mov %rbx, %rcx          # rcx = y pointer
    mov %r13, %r8
    shr $2, %r8             # r8 = n/4
    mov %r13, %r9
    and $3, %r9             # r9 = n%4

    test %r8, %r8
    jz  .Lsc_tail
.Lsc:
    vmovupd (%rax), %ymm2
    vmovupd (%rcx), %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)
    add $32, %rax
    add $32, %rcx
    dec %r8
    jnz .Lsc

.Lsc_tail:
    test %r9, %r9
    jz  .Lnext_row
.Lsc_tail_loop:
    vmovsd (%rax), %xmm2
    vmovsd (%rcx), %xmm3
    vmulpd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    movsd %xmm3, (%rcx)
    add $8, %rax
    add $8, %rcx
    dec %r9
    jnz .Lsc_tail_loop

.Lnext_row:
    # Advance to next row
    add %r11, %r14
    add $8, %r10
    dec %r12
    jnz .Louter

    vzeroupper
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
