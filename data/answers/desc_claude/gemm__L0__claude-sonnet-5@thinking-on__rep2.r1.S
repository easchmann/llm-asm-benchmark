    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Arguments (SysV ABI):
    # rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
    # rcx = C, r8 = A, r9 = B

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12        # r12 = ni
    mov  %rsi, %r13        # r13 = nj
    mov  %rdx, %r14        # r14 = nk
    mov  %rcx, %r15        # r15 = C
    mov  %r8,  %rbx        # rbx = A
    mov  %r9,  %rbp        # rbp = B

    vbroadcastsd %xmm0, %ymm14   # ymm14 = alpha broadcast
    vbroadcastsd %xmm1, %ymm15   # ymm15 = beta broadcast

    xor  %r10, %r10        # r10 = i
.Louter:
    cmp  %r12, %r10
    jge  .Lend

    # rowC = C + i*nj*8
    mov  %r10, %rax
    imul %r13, %rax
    lea  (%r15,%rax,8), %r8

    # ---- Step 1: scale row C[i,:] by beta ----
    mov  %r13, %rcx
    and  $-4, %rcx         # rcx = nj rounded down to multiple of 4

    xor  %r9, %r9
.Lscale_vec:
    cmp  %rcx, %r9
    jge  .Lscale_rem
    vmovupd (%r8,%r9,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r9,8)
    add  $4, %r9
    jmp  .Lscale_vec
.Lscale_rem:
    cmp  %r13, %r9
    jge  .Lscale_done
    vmovsd (%r8,%r9,8), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%r9,8)
    inc  %r9
    jmp  .Lscale_rem
.Lscale_done:

    # rowA_base = i*nk  (used to index A[i*nk + k])
    mov  %r10, %rsi
    imul %r14, %rsi

    # ---- Step 2: k loop ----
    xor  %r11, %r11        # r11 = k
.Lk_loop:
    cmp  %r14, %r11
    jge  .Lk_done

    # a_val = A[i*nk + k]
    lea  (%rsi,%r11), %rax
    vmovsd (%rbx,%rax,8), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0     # xmm0 = alpha * a_val = t

    vbroadcastsd %xmm0, %ymm1       # ymm1 = t broadcast

    # Bptr = B + k*nj*8
    mov  %r11, %rax
    imul %r13, %rax
    lea  (%rbp,%rax,8), %rdx

    mov  %r13, %rcx
    and  $-4, %rcx

    xor  %r9, %r9
.Lj_vec:
    cmp  %rcx, %r9
    jge  .Lj_rem
    vmovupd (%r8,%r9,8), %ymm2      # C
    vmovupd (%rdx,%r9,8), %ymm3     # B
    vfmadd231pd %ymm3, %ymm1, %ymm2 # ymm2 = t*B + C
    vmovupd %ymm2, (%r8,%r9,8)
    add  $4, %r9
    jmp  .Lj_vec
.Lj_rem:
    cmp  %r13, %r9
    jge  .Lj_done
    vmovsd (%r8,%r9,8), %xmm2
    vmovsd (%rdx,%r9,8), %xmm3
    vfmadd231sd %xmm3, %xmm1, %xmm2
    vmovsd %xmm2, (%r8,%r9,8)
    inc  %r9
    jmp  .Lj_rem
.Lj_done:

    inc  %r11
    jmp  .Lk_loop
.Lk_done:

    inc  %r10
    jmp  .Louter

.Lend:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size gemm, .-gemm
