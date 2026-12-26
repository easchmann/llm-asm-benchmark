    .text
    .globl syrk
    .type syrk,@function

syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Integer args: rdi=n, rsi=m, rdx=C, rcx=A
    # FP args:      xmm0=alpha, xmm1=beta  (kept untouched throughout)

    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = m
    mov     %rdx, %r14          # r14 = C
    mov     %rcx, %r15          # r15 = A

    xor     %rbx, %rbx          # rbx = i = 0

.outer:
    cmp     %r12, %rbx
    jge     .done

    # Ai = A + i*m*8   -> store in r9
    mov     %rbx, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %r9

    xor     %rbp, %rbp          # rbp = j = 0

.inner:
    cmp     %rbx, %rbp
    jg      .inner_done

    # Aj = A + j*m*8   -> store in r10
    mov     %rbp, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %r10

    # ---- dot product of A[i][:] and A[j][:] over m elements ----
    mov     %r9,  %rdx           # pa
    mov     %r10, %rsi           # pb
    mov     %r13, %r8            # cnt = m

    vxorpd  %ymm2, %ymm2, %ymm2  # accumulator (4 doubles)

.dotloop4:
    cmp     $4, %r8
    jl      .dotrem

    vmovupd (%rdx), %ymm3
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    add     $32, %rdx
    add     $32, %rsi
    sub     $4, %r8
    jmp     .dotloop4

.dotrem:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd       %xmm3, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2   # low lane of xmm2 = sum of 4 lanes

.dotloop1:
    cmp     $0, %r8
    je      .dotdone

    vmovsd  (%rdx), %xmm3
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    add     $8, %rdx
    add     $8, %rsi
    dec     %r8
    jmp     .dotloop1

.dotdone:
    # xmm2 (low) = dot product
    vmulsd  %xmm0, %xmm2, %xmm2      # alpha * dot

    # Cij = C + (i*n + j)*8
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %rbp, %rax
    lea     (%r14,%rax,8), %r11

    vmovsd  (%r11), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3      # beta * C[i][j]
    vaddsd  %xmm2, %xmm3, %xmm3      # + alpha*dot
    vmovsd  %xmm3, (%r11)

    inc     %rbp
    jmp     .inner

.inner_done:
    inc     %rbx
    jmp     .outer

.done:
    vzeroupper

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size syrk, .-syrk
