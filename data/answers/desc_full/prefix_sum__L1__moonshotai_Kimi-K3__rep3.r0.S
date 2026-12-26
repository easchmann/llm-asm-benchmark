    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xor     %ecx, %ecx              # i = 0
    cmp     $4, %rdi
    jb      .Lscalar_entry          # n < 4: scalar only

    mov     %rdi, %r8
    and     $-4, %r8                # r8 = n rounded down to multiple of 4
    vmovdqa .LCmask1(%rip), %ymm5   # [ 0,-1,-1,-1 ]
    vmovdqa .LCmask2(%rip), %ymm6   # [ 0, 0,-1,-1 ]
    vpxor   %xmm4, %xmm4, %xmm4     # running sum, broadcast in all lanes

    .p2align 4
.Lvloop:
    vmovdqu (%rsi,%rcx,8), %ymm0    # y0 = [a0,a1,a2,a3]
    # y0 += (y0 shifted left by one 64-bit lane, zero fill)
    vpermq  $0x90, %ymm0, %ymm1     # y1 = [a0,a0,a1,a2]
    vpand   %ymm5, %ymm1, %ymm1     # y1 = [ 0,a0,a1,a2]
    vpaddq  %ymm1, %ymm0, %ymm0     # y0 = [a0, a0+a1, a1+a2, a2+a3]
    # y0 += (y0 shifted left by two 64-bit lanes, zero fill)
    vpermq  $0x40, %ymm0, %ymm1     # y1 = [y0_0,y0_0,y0_0,y0_1]
    vpand   %ymm6, %ymm1, %ymm1     # y1 = [   0,   0,y0_0,y0_1]
    vpaddq  %ymm1, %ymm0, %ymm0     # y0 = in-vector prefix sums
    # add running total and store
    vpaddq  %ymm4, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rcx,8)
    vpermq  $0xFF, %ymm0, %ymm4     # new running sum = broadcast lane 3
    add     $4, %rcx
    cmp     %r8, %rcx
    jb      .Lvloop

    # extract scalar running sum (lane 3 of the broadcast)
    vextracti128 $1, %ymm4, %xmm0
    vpextrq $1, %xmm0, %rax
    cmp     %rdi, %rcx
    jae     .Ldone

    .p2align 4
.Ltail:                             # scalar remainder
    add     (%rsi,%rcx,8), %rax
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rcx, %rdi
    jne     .Ltail
.Ldone:
    vzeroupper
    ret

.Lscalar_entry:                     # n < 4 path
    xor     %eax, %eax              # s = 0
.Lsloop:
    add     (%rsi,%rcx,8), %rax
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rcx, %rdi
    jne     .Lsloop
    ret
    .size   prefix_sum, .-prefix_sum

    .section .rodata
    .p2align 5
.LCmask1:
    .quad   0, -1, -1, -1
.LCmask2:
    .quad   0, 0, -1, -1

    .section .note.GNU-stack,"",@progbits
