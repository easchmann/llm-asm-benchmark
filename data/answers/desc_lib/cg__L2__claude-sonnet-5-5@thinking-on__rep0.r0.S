    .text
    .globl cg
    .type cg, @function

# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
# work layout: r = work[0,N), p = work[N,2N), Ap = work[2N,3N)
# Frame: 0(%rsp)=b, 8(%rsp)=x, 16(%rsp)=rr
cg:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    mov 56(%rsp), %rbp          # work
    sub $24, %rsp
    mov %r8, 0(%rsp)
    mov %r9, 8(%rsp)
    mov %rdi, %r12              # nx
    mov %rsi, %r13              # ny
    mov %rdx, %r14              # nz
    mov %rcx, %r15              # iters
    mov %r12, %rbx
    imul %r13, %rbx
    imul %r14, %rbx             # N

    # Ap = A x
    mov 8(%rsp), %rdi
    mov %rbx, %rax
    shl $4, %rax
    lea (%rbp,%rax), %rsi
    call .Lapply

    # r = b - Ap, p = r, rr = r.r
    mov 0(%rsp), %rsi
    mov %rbx, %rax
    shl $3, %rax
    lea (%rbp,%rax), %r9
    lea (%r9,%rax), %r10
    vxorpd %xmm2, %xmm2, %xmm2
    xor %ecx, %ecx
.Linit:
    cmp %rbx, %rcx
    jge .Linit_done
    vmovsd (%rsi,%rcx,8), %xmm0
    vsubsd (%r10,%rcx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%rcx,8)
    vmovsd %xmm0, (%r9,%rcx,8)
    vmulsd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2
    inc %rcx
    jmp .Linit
.Linit_done:
    vmovsd %xmm2, 16(%rsp)

.Liter:
    test %r15, %r15
    jle .Lend
    mov %rbx, %rax
    shl $3, %rax
    lea (%rbp,%rax), %rdi       # p
    lea (%rdi,%rax), %rsi       # Ap
    call .Lapply

    mov %rbx, %rax
    shl $3, %rax
    lea (%rbp,%rax), %r9        # p
    lea (%r9,%rax), %r10        # Ap
    mov 8(%rsp), %rdx           # x

    # pAp
    vxorpd %xmm2, %xmm2, %xmm2
    xor %ecx, %ecx
.Lp1:
    cmp %rbx, %rcx
    jge .Lp1_done
    vmovsd (%r9,%rcx,8), %xmm0
    vmulsd (%r10,%rcx,8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    inc %rcx
    jmp .Lp1
.Lp1_done:
    vmovsd 16(%rsp), %xmm4      # rr
    vdivsd %xmm2, %xmm4, %xmm3  # alpha

    vxorpd %xmm5, %xmm5, %xmm5
    xor %ecx, %ecx
.Lp2:
    cmp %rbx, %rcx
    jge .Lp2_done
    vmovsd (%r9,%rcx,8), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vaddsd (%rdx,%rcx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rcx,8)
    vmovsd (%r10,%rcx,8), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vmovsd (%rbp,%rcx,8), %xmm0
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%rcx,8)
    vmulsd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm5, %xmm5
    inc %rcx
    jmp .Lp2
.Lp2_done:
    vdivsd %xmm4, %xmm5, %xmm6  # beta

    xor %ecx, %ecx
.Lp3:
    cmp %rbx, %rcx
    jge .Lp3_done
    vmovsd (%r9,%rcx,8), %xmm0
    vmulsd %xmm6, %xmm0, %xmm0
    vaddsd (%rbp,%rcx,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rcx,8)
    inc %rcx
    jmp .Lp3
.Lp3_done:
    vmovsd %xmm5, 16(%rsp)
    dec %r15
    jmp .Liter

.Lend:
    vmovsd 16(%rsp), %xmm0
    vzeroupper
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# dst(r8) = 6*src(r9), n=r10. Clobbers rax, r11, ymm0
.Lscale:
    mov %r10, %rax
    and $-4, %rax
    xor %r11d, %r11d
.Lsc1:
    cmp %rax, %r11
    jge .Lsc2
    vmulpd (%r9,%r11,8), %ymm15, %ymm0
    vmovupd %ymm0, (%r8,%r11,8)
    add $4, %r11
    jmp .Lsc1
.Lsc2:
    cmp %r10, %r11
    jge .Lsc3
    vmulsd (%r9,%r11,8), %xmm15, %xmm0
    vmovsd %xmm0, (%r8,%r11,8)
    inc %r11
    jmp .Lsc2
.Lsc3:
    ret

# dst(r8) -= src(r9), n=r10. Clobbers rax, r11, ymm0
.Lsub:
    mov %r10, %rax
    and $-4, %rax
    xor %r11d, %r11d
.Lsb1:
    cmp %rax, %r11
    jge .Lsb2
    vmovupd (%r8,%r11,8), %ymm0
    vsubpd (%r9,%r11,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r11,8)
    add $4, %r11
    jmp .Lsb1
.Lsb2:
    cmp %r10, %r11
    jge .Lsb3
    vmovsd (%r8,%r11,8), %xmm0
    vsubsd (%r9,%r11,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%r11,8)
    inc %r11
    jmp .Lsb2
.Lsb3:
    ret

# out(rsi) = A * u(rdi). Uses r12=nx, r13=ny, r14=nz.
.Lapply:
    mov $6, %eax
    vcvtsi2sd %eax, %xmm15, %xmm15
    vbroadcastsd %xmm15, %ymm15
    xor %ecx, %ecx              # i
.Lai:
    cmp %r12, %rcx
    jge .Lapply_done
    xor %edx, %edx              # j
.Laj:
    cmp %r13, %rdx
    jge .Laj_end
    mov %rsi, %r8
    mov %rdi, %r9
    mov %r14, %r10
    call .Lscale
    lea 8(%rsi), %r8            # out[k] -= u[k-1]
    mov %rdi, %r9
    lea -1(%r14), %r10
    call .Lsub
    mov %rsi, %r8               # out[k] -= u[k+1]
    lea 8(%rdi), %r9
    lea -1(%r14), %r10
    call .Lsub
    test %rdx, %rdx
    jz .La1
    mov %r14, %rax
    shl $3, %rax
    mov %rsi, %r8
    mov %rdi, %r9
    sub %rax, %r9
    mov %r14, %r10
    call .Lsub
.La1:
    lea 1(%rdx), %rax
    cmp %r13, %rax
    jge .La2
    mov %r14, %rax
    shl $3, %rax
    mov %rsi, %r8
    lea (%rdi,%rax), %r9
    mov %r14, %r10
    call .Lsub
.La2:
    test %rcx, %rcx
    jz .La3
    mov %r13, %rax
    imul %r14, %rax
    shl $3, %rax
    mov %rsi, %r8
    mov %rdi, %r9
    sub %rax, %r9
    mov %r14, %r10
    call .Lsub
.La3:
    lea 1(%rcx), %rax
    cmp %r12, %rax
    jge .La4
    mov %r13, %rax
    imul %r14, %rax
    shl $3, %rax
    mov %rsi, %r8
    lea (%rdi,%rax), %r9
    mov %r14, %r10
    call .Lsub
.La4:
    lea (%rdi,%r14,8), %rdi
    lea (%rsi,%r14,8), %rsi
    inc %rdx
    jmp .Laj
.Laj_end:
    inc %rcx
    jmp .Lai
.Lapply_done:
    ret

    .size cg, .-cg
    .section .note.GNU-stack,"",@progbits
