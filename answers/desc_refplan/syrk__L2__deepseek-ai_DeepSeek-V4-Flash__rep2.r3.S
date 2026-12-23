    .text
    .globl syrk
    .type syrk, @function

syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    vzeroupper

    # Save parameters
    mov     %rdi, %r13          # n
    mov     %rsi, %r14          # m
    mov     %rdx, %r12          # C
    mov     %rcx, %r15          # A

    # Keep alpha and beta in xmm6, xmm7 (callee-saved)
    vmovapd %xmm0, %xmm6
    vmovapd %xmm1, %xmm7

    # rbx = m & -4 (vector limit)
    mov     %r14, %rbx
    and     $-4, %rbx

    # Outer loop over i
    xor     %r8d, %r8d          # r8 = i
.Louter:
    cmp     %r13, %r8
    jge     .Ldone

    # r9 = A + i*m
    mov     %r15, %r9
    mov     %r8, %rax
    imul    %r14, %rax
    shl     $3, %rax
    add     %rax, %r9

    # r10 = row j of A, start at A
    mov     %r15, %r10

    # r11 = j = 0
    xor     %r11d, %r11d

.Linner:
    cmp     %r8, %r11
    jg      .Lnext_i

    # Dot product: sum A[i][k]*A[j][k] for k=0..m-1
    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator

    # Vector part
    xor     %eax, %eax
    test    %rbx, %rbx
    jz      .Lvec_done

.Lvec_loop:
    vmovupd (%r9,%rax,8), %ymm3
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $4, %rax
    cmp     %rbx, %rax
    jl      .Lvec_loop

.Lvec_done:
    # Reduce ymm2 (4 doubles) to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm5   # upper half to xmm5
    vaddpd  %xmm5, %xmm2, %xmm2     # xmm2 = [a0+a2, a1+a3]
    vmovapd %xmm2, %xmm5            # copy
    vunpckhpd %xmm5, %xmm2, %xmm5   # xmm5 = high element
    vaddsd  %xmm5, %xmm2, %xmm2     # now low = total

    # Scalar tail: k from rbx to m-1
    mov     %rbx, %rax
.Lscalar_tail:
    cmp     %r14, %rax
    jge     .Ltail_done
    vmovsd  (%r9,%rax,8), %xmm3
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %rax
    jmp     .Lscalar_tail

.Ltail_done:
    # result = beta * C[i][j] + alpha * dot
    movsd   (%r12,%r11,8), %xmm3    # C[i][j]
    vmulsd  %xmm7, %xmm3, %xmm3    # beta * C
    vmulsd  %xmm6, %xmm2, %xmm2    # alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3    # result
    movsd   %xmm3, (%r12,%r11,8)   # store

    inc     %r11
    add     %r14, %r10
    jmp     .Linner

.Lnext_i:
    lea     (%r12,%r13,8), %r12
    inc     %r8
    jmp     .Louter

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size syrk, .-syrk
