    .text
    .globl trmm
    .type trmm,@function
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12          # r12 = m
    mov  %rsi, %r13          # r13 = n
    vmovapd %xmm0, %xmm15    # xmm15(low) = alpha
    mov  %rdx, %r14          # r14 = A
    mov  %rcx, %r15          # r15 = B

    mov  %r12, %r11
    shl  $3, %r11            # r11 = m*8

    mov  %r13, %r8
    shl  $3, %r8             # r8 = n*8

    vbroadcastsd %xmm15, %ymm14   # ymm14 = alpha broadcast

    xor  %r10, %r10          # i = 0
.Louter:
    cmp  %r12, %r10
    jge  .Louter_done

    # rowB_i pointer -> rax = B + i*n*8
    mov  %r10, %rax
    imul %r8, %rax
    add  %r15, %rax

    # k = i + 1
    lea  1(%r10), %r9

    # Aik pointer -> rbx = A + ((i+1)*m + i)*8
    mov  %r10, %rbx
    imul %r11, %rbx
    add  %r11, %rbx
    mov  %r10, %rdx
    shl  $3, %rdx
    add  %rdx, %rbx
    add  %r14, %rbx

    # rowBk pointer -> rbp = rowB_i + n*8   (B + (i+1)*n*8)
    mov  %rax, %rbp
    add  %r8, %rbp

.Lk_loop:
    cmp  %r12, %r9
    jge  .Lk_done

    vbroadcastsd (%rbx), %ymm0      # ymm0 = c = A[k,i] broadcast

    xor  %rcx, %rcx
    mov  %r13, %rdx
    and  $-4, %rdx
.Lvec_loop:
    cmp  %rdx, %rcx
    jge  .Lvec_done
    vmulpd (%rbp,%rcx,8), %ymm0, %ymm3
    vaddpd (%rax,%rcx,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rax,%rcx,8)
    add  $4, %rcx
    jmp  .Lvec_loop
.Lvec_done:
.Lrem_loop:
    cmp  %r13, %rcx
    jge  .Lrem_done
    vmovsd (%rbp,%rcx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vaddsd (%rax,%rcx,8), %xmm3, %xmm3
    vmovsd %xmm3, (%rax,%rcx,8)
    inc  %rcx
    jmp  .Lrem_loop
.Lrem_done:

    add  %r11, %rbx
    add  %r8, %rbp
    inc  %r9
    jmp  .Lk_loop
.Lk_done:

    xor  %rcx, %rcx
    mov  %r13, %rdx
    and  $-4, %rdx
.Lscale_vec:
    cmp  %rdx, %rcx
    jge  .Lscale_vec_done
    vmulpd (%rax,%rcx,8), %ymm14, %ymm2
    vmovupd %ymm2, (%rax,%rcx,8)
    add  $4, %rcx
    jmp  .Lscale_vec
.Lscale_vec_done:
.Lscale_rem:
    cmp  %r13, %rcx
    jge  .Lscale_rem_done
    vmovsd (%rax,%rcx,8), %xmm2
    vmulsd %xmm15, %xmm2, %xmm2
    vmovsd %xmm2, (%rax,%rcx,8)
    inc  %rcx
    jmp  .Lscale_rem
.Lscale_rem_done:

    inc  %r10
    jmp  .Louter
.Louter_done:

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    vzeroupper
    ret
    .size trmm, .-trmm
