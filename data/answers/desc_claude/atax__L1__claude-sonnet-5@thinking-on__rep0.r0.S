    .text
    .globl atax
    .type atax, @function

atax:
    # Args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12      # m
    mov     %rsi, %r13      # n
    mov     %rdx, %r14      # A
    mov     %rcx, %r15      # x
    mov     %r8,  %rbx      # y
    mov     %r9,  %rbp      # tmp

    # ---- zero y[0..n-1] ----
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar zero
    xor     %rax, %rax
    mov     %r13, %rdx
    and     $-4, %rdx

.Lzero_vec:
    cmp     %rdx, %rax
    jge     .Lzero_vec_done
    vmovupd %ymm5, (%rbx,%rax,8)
    add     $4, %rax
    jmp     .Lzero_vec
.Lzero_vec_done:

.Lzero_scalar:
    cmp     %r13, %rax
    jge     .Lzero_scalar_done
    movsd   %xmm5, (%rbx,%rax,8)
    inc     %rax
    jmp     .Lzero_scalar
.Lzero_scalar_done:

    # mask for vector part of inner loops (n rounded down to multiple of 4)
    mov     %r13, %rdx
    and     $-4, %rdx

    xor     %r10, %r10        # i = 0

.Louter:
    cmp     %r12, %r10
    jge     .Louter_done

    # row pointer: A + i*n
    mov     %r10, %rax
    imul    %r13, %rax
    lea     (%r14,%rax,8), %rsi    # rsi = row pointer

    # ---- dot product: tmp[i] = sum_j row[j]*x[j] ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rcx, %rcx

.Ldot_vec:
    cmp     %rdx, %rcx
    jge     .Ldot_vec_done
    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd (%r15,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rcx
    jmp     .Ldot_vec
.Ldot_vec_done:

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0[0] = horizontal sum

.Ldot_scalar:
    cmp     %r13, %rcx
    jge     .Ldot_scalar_done
    movsd   (%rsi,%rcx,8), %xmm1
    movsd   (%r15,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .Ldot_scalar
.Ldot_scalar_done:

    movsd   %xmm0, (%rbp,%r10,8)    # tmp[i] = xmm0

    vbroadcastsd %xmm0, %ymm4        # broadcast tmp[i]

    # ---- update: y[j] += row[j]*tmp[i] ----
    xor     %rcx, %rcx

.Lupd_vec:
    cmp     %rdx, %rcx
    jge     .Lupd_vec_done
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd (%rbx,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rcx,8)
    add     $4, %rcx
    jmp     .Lupd_vec
.Lupd_vec_done:

.Lupd_scalar:
    cmp     %r13, %rcx
    jge     .Lupd_scalar_done
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rbx,%rcx,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rbx,%rcx,8)
    inc     %rcx
    jmp     .Lupd_scalar
.Lupd_scalar_done:

    inc     %r10
    jmp     .Louter

.Louter_done:
    vzeroupper

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size atax, .-atax
