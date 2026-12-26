# mm2: D = alpha*A*B*C + beta*D  (tmp used as scratch for alpha*A*B)
# GNU assembler, AT&T syntax, System V x86-64.
# Uses AVX/AVX2 (vbroadcastsd), no AVX-512, no external calls.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp

    # Save stack arguments and spill loop-invariant values.
    # After 5 pushes + 48 bytes of locals, caller stack args are at
    # rsp+96 (B), rsp+104 (C), rsp+112 (D).
    mov %rdx, (%rsp)            # nk
    mov %rcx, 8(%rsp)           # nl
    mov 96(%rsp), %rbx
    mov %rbx, 16(%rsp)          # B
    mov 104(%rsp), %rbx
    mov %rbx, 24(%rsp)          # C
    mov 112(%rsp), %rbx
    mov %rbx, 32(%rsp)          # D

    vbroadcastsd %xmm0, %ymm15  # alpha in every lane
    vbroadcastsd %xmm1, %ymm13  # beta in every lane

    mov %r9, %r12               # r12 = current row of A
    mov %r8, %r13               # r13 = current row of tmp
    mov 16(%rsp), %rbx          # rbx = B base
    mov %rdi, %r10              # i counter

############################ Phase 1: tmp = alpha * A * B ##############
.Lp1_i:
    # Zero row of tmp (nj doubles at r13)
    mov %rsi, %rbp
    shl $3, %rbp                # nj*8 bytes
    lea (%r13,%rbp), %rdx       # end pointer
    mov %r13, %r11
.Lp1_zv:
    mov %rdx, %rax
    sub %r11, %rax
    cmp $32, %rax
    jb .Lp1_zt
    vpxor %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    add $32, %r11
    jmp .Lp1_zv
.Lp1_zt:
    cmp %rdx, %r11
    jae .Lp1_zd
    movq $0, (%r11)
    add $8, %r11
    jmp .Lp1_zt
.Lp1_zd:

    # k loop: for each k, tmp_row += A[i][k] * B[k][:]
    mov (%rsp), %rdx            # nk
    mov %rbx, %r15              # Brow = B + k*nj
.Lp1_k:
    vbroadcastsd (%r12), %ymm14 # a = A[i][k]
    lea (%r15,%rsi,8), %rbp     # end of B row
    xor %eax, %eax              # byte offset within row
.Lp1_kv:
    mov %rbp, %r14
    sub %rax, %r14
    cmp $32, %r14
    jb .Lp1_kt
    vmovupd (%r15,%rax), %ymm0
    vmulpd %ymm0, %ymm0, %ymm14
    vaddpd (%r13,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax)
    add $32, %rax
    jmp .Lp1_kv
.Lp1_kt:
    cmp %rbp, %rax
    jae .Lp1_kd
    vmovsd (%r15,%rax), %xmm0
    vmulsd %xmm0, %xmm0, %xmm14
    vaddsd (%r13,%rax), %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rax)
    add $8, %rax
    jmp .Lp1_kt
.Lp1_kd:
    add $8, %r12                # next A element
    lea (%r15,%rsi,8), %r15     # next B row
    dec %rdx
    jnz .Lp1_k

    # Scale row of tmp by alpha
    mov %rsi, %rbp
    shl $3, %rbp
    xor %eax, %eax
.Lp1_sv:
    mov %rbp, %r14
    sub %rax, %r14
    cmp $32, %r14
    jb .Lp1_st
    vmovupd (%r13,%rax), %ymm0
    vmulpd %ymm0, %ymm0, %ymm15
    vmovupd %ymm0, (%r13,%rax)
    add $32, %rax
    jmp .Lp1_sv
.Lp1_st:
    cmp %rbp, %rax
    jae .Lp1_sd
    vmovsd (%r13,%rax), %xmm0
    vmulsd %xmm0, %xmm0, %xmm15
    vmovsd %xmm0, (%r13,%rax)
    add $8, %rax
    jmp .Lp1_st
.Lp1_sd:
    lea (%r13,%rsi,8), %r13     # next tmp row
    dec %r10
    jnz .Lp1_i

############################ Phase 2: D = tmp*C + beta*D ################
    mov %r8, %r13               # r13 = current row of tmp
    mov 32(%rsp), %r14          # r14 = current row of D
    mov 8(%rsp), %rbp
    shl $3, %rbp                # nl*8 bytes, constant
    mov %rdi, %r12              # i counter

.Lp2_i:
    # Scale row of D by beta (in place)
    xor %eax, %eax
.Lp2_bv:
    mov %rbp, %rdx
    sub %rax, %rdx
    cmp $32, %rdx
    jb .Lp2_bt
    vmovupd (%r14,%rax), %ymm0
    vmulpd %ymm0, %ymm0, %ymm13
    vmovupd %ymm0, (%r14,%rax)
    add $32, %rax
    jmp .Lp2_bv
.Lp2_bt:
    cmp %rbp, %rax
    jae .Lp2_bd
    vmovsd (%r14,%rax), %xmm0
    vmulsd %xmm0, %xmm0, %xmm13
    vmovsd %xmm0, (%r14,%rax)
    add $8, %rax
    jmp .Lp2_bt
.Lp2_bd:

    # j loop: D_row += tmp[i][j] * C[j][:]
    mov 24(%rsp), %r15          # r15 = C + j*nl (row of C)
    mov %rsi, %rdx              # j counter
.Lp2_j:
    vbroadcastsd (%r13), %ymm14 # t = tmp[i][j]
    xor %eax, %eax
.Lp2_dv:
    mov %rbp, %r11
    sub %rax, %r11
    cmp $32, %r11
    jb .Lp2_dt
    vmovupd (%r15,%rax), %ymm0
    vmulpd %ymm0, %ymm0, %ymm14
    vaddpd (%r14,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax)
    add $32, %rax
    jmp .Lp2_dv
.Lp2_dt:
    cmp %rbp, %rax
    jae .Lp2_dj
    vmovsd (%r15,%rax), %xmm0
    vmulsd %xmm0, %xmm0, %xmm14
    vaddsd (%r14,%rax), %xmm0, %xmm0
    vmovsd %xmm0, (%r14,%rax)
    add $8, %rax
    jmp .Lp2_dt
.Lp2_dj:
    add $8, %r13                # next tmp element (row advance happens automatically)
    add %rbp, %r15              # next C row
    dec %rdx
    jnz .Lp2_j

    add %rbp, %r14              # next D row
    dec %r12
    jnz .Lp2_i

    vzeroupper
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .note.GNU-stack,"",@progbits
