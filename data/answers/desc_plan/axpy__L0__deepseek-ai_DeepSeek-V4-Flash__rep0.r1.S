.text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    cmp $4, %rdi
    jl  .Ltail

    vbroadcastsd %xmm0, %ymm3

    mov %rdi, %rax
    shr $2, %rax          # rax = n/4

.Lloop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    add $32, %rsi
    add $32, %rdx
    dec %rax
    jnz .Lloop

    # Compute remainder
    mov %rdi, %rcx
    and $3, %rcx
    test %rcx, %rcx
    jz  .Ldone

.Ltail:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdx), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)

    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .Ltail
    jmp .Ldone

    # For n < 4, we reach here with rcx uninitialized!
    # Need to set rcx = rdi before jumping to .Ltail

.Ltail_entry:
    # This label is not used correctly; let me restructure.

.text
.globl axpy
.type axpy, @function
axpy:
    cmp $4, %rdi
    jl  .Lscalar_only

    vbroadcastsd %xmm0, %ymm3
    mov %rdi, %rax
    shr $2, %rax

.Lloop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    add $32, %rsi
    add $32, %rdx
    dec %rax
    jnz .Lloop

    mov %rdi, %rcx
    and $3, %rcx
    jz  .Ldone

.Ltail:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdx), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)

    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz .Ltail
    jmp .Ldone

.Lscalar_only:
    mov %rdi, %rcx
    jmp .Ltail

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
