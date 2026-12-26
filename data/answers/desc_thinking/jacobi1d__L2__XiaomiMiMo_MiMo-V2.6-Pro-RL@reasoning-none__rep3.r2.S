    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    cmp     $3, %rsi
    jl      .Ldone
    test    %rdi, %rdi
    jle     .Ldone

    movabs  $0x3FD5555555555555, %rax
    vmovq   %rax, %xmm7
    vbroadcastsd %xmm7, %ymm7

    mov     %rsi, %r8
    sub     $2, %r8

    lea     8(%rdx), %r9
    lea     8(%rcx), %r10

    mov     %r8, %r11
    and     $-4, %r11

    mov     %r8, %eax

.Ltime:
    mov     %eax, %r8d
    and     $3, %r8d

    mov     %r11, %ecx

.Ls1_vec_loop:
    test    %ecx, %ecx
    jle     .Ls1_tail
    sub     $4, %ecx
    vmovupd -8(%r9,%rcx,8), %ymm0
    vmovupd  0(%r9,%rcx,8), %ymm1
    vmovupd  8(%r9,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rcx,8)
    jmp     .Ls1_vec_loop

.Ls1_tail:
    mov     %r11, %ecx
.Ls1_sca_loop:
    test    %r8d, %r8d
    jle     .Ls1_done
    movsd   -8(%r9,%rcx,8), %xmm0
    addsd    0(%r9,%rcx,8), %xmm0
    addsd    8(%r9,%rcx,8), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r10,%rcx,8)
    inc     %rcx
    dec     %r8d
    jmp     .Ls1_sca_loop
.Ls1_done:

    mov     %eax, %r8d
    and     $3, %r8d

    mov     %r11, %ecx

.Ls2_vec_loop:
    test    %ecx, %ecx
    jle     .Ls2_tail
    sub     $4, %ecx
    vmovupd -8(%r10,%rcx,8), %ymm0
    vmovupd  0(%r10,%rcx,8), %ymm1
    vmovupd  8(%r10,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rcx,8)
    jmp     .Ls2_vec_loop

.Ls2_tail:
    mov     %r11, %rcx
.Ls2_sca_loop:
    test    %r8d, %r8d
    jle     .Ls2_done
    movsd   -8(%r10,%rcx,8), %xmm0
    addsd    0(%r10,%rcx,8), %xmm0
    addsd    8(%r10,%rcx,8), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r9,%rcx,8)
    inc     %rcx
    dec     %r8d
    jmp     .Ls2_sca_loop
.Ls2_done:

    dec     %rdi
    jnz     .Ltime

.Ldone:
    ret
