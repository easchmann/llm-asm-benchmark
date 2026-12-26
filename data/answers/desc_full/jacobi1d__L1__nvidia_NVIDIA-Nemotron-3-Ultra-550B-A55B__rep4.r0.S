.section .rodata
.align 32
inv3:
    .double 0.33333333333333333333, 0.33333333333333333333, 0.33333333333333333333, 0.33333333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Broadcast 1/3 to ymm0
    vbroadcastsd inv3(%rip), %ymm0

    # Compute n-2, max_offset = 8*(n-2), vec_count = (n-2)/4
    mov %rsi, %rax
    sub $2, %rax            # rax = n-2
    mov %rax, %r9
    shl $3, %r9             # r9 = max_offset
    shr $2, %rax            # rax = vec_count
    mov %rax, %r11          # r11 = vec_count
    mov %rdi, %r10          # r10 = tsteps (outer loop counter)

.Louter_loop:
    # ---------- Step 1: B from A ----------
    mov $8, %r8             # offset = 8 (i=1)
    mov %r11, %rax          # rax = vec_count
    test %rax, %rax
    jz .Lskip_vec1
.Lvec_loop1:
    vmovupd -8(%rdx, %r8), %ymm1    # A[i-1 .. i+2]
    vmovupd (%rdx, %r8), %ymm2      # A[i   .. i+3]
    vmovupd 8(%rdx, %r8), %ymm3     # A[i+1 .. i+4]
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1      # multiply by 1/3
    vmovupd %ymm1, (%rcx, %r8)      # store to B[i .. i+3]
    add $32, %r8
    dec %rax
    jnz .Lvec_loop1
.Lskip_vec1:
    # Scalar remainder for Step 1
    cmp %r9, %r8
    jg .Lscalar_done1
.Lscalar_loop1:
    vmovsd -8(%rdx, %r8), %xmm1
    vmovsd (%rdx, %r8), %xmm2
    vmovsd 8(%rdx, %r8), %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rcx, %r8)
    add $8, %r8
    cmp %r9, %r8
    jle .Lscalar_loop1
.Lscalar_done1:

    # ---------- Step 2: A from B ----------
    mov $8, %r8             # offset = 8
    mov %r11, %rax          # rax = vec_count
    test %rax, %rax
    jz .Lskip_vec2
.Lvec_loop2:
    vmovupd -8(%rcx, %r8), %ymm1    # B[i-1 .. i+2]
    vmovupd (%rcx, %r8), %ymm2      # B[i   .. i+3]
    vmovupd 8(%rcx, %r8), %ymm3     # B[i+1 .. i+4]
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx, %r8)      # store to A[i .. i+3]
    add $32, %r8
    dec %rax
    jnz .Lvec_loop2
.Lskip_vec2:
    # Scalar remainder for Step 2
    cmp %r9, %r8
    jg .Lscalar_done2
.Lscalar_loop2:
    vmovsd -8(%rcx, %r8), %xmm1
    vmovsd (%rcx, %r8), %xmm2
    vmovsd 8(%rcx, %r8), %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx, %r8)
    add $8, %r8
    cmp %r9, %r8
    jle .Lscalar_loop2
.Lscalar_done2:

    dec %r10
    jnz .Louter_loop

    ret
.size jacobi1d, .-jacobi1d
