# heat3d - 3D heat equation, Jacobi iteration (A->B, B->A per timestep)
# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# Per point: dst = c + 0.125 * ( (xm+xp-2c) + (ym+yp-2c) + (zm+zp-2c) )
#          = c + 0.125 * ( xm+xp+ym+yp+zm+zp - 6*c )
    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdx, %rbx              # rbx = src base (starts as A)
    mov     %rcx, %r12              # r12 = dst base (starts as B)
    lea     -2(%rsi), %rbp          # rbp = m = n-2 (interior extent)
    lea     (,%rsi,8), %r8          # r8  = 8*n     (j stride, bytes)
    mov     %rsi, %rax
    imul    %rsi, %rax              # rax = n*n
    lea     (,%rax,8), %r9          # r9  = 8*n*n   (i stride, bytes)
    mov     %r8, %r13
    neg     %r13                    # r13 = -8*n
    mov     %r9, %r14
    neg     %r14                    # r14 = -8*n*n
    add     %rdi, %rdi              # rdi = 2*tsteps (sweep counter)

    vbroadcastsd .LC_0p125(%rip), %ymm14
    vbroadcastsd .LC_6(%rip), %ymm15

    test    %rdi, %rdi
    jz      .Lepilogue              # tsteps == 0 -> no-op

# ---- one sweep: dst = src + 0.125*(sum of 6 neighbours - 6*src) ----
.Lsweep:
    # cursors at element (1,1,1): byte offset 8*(n*n + n + 1)
    lea     8(%rbx,%r8), %r10       # src cursor
    add     %r9, %r10
    lea     8(%r12,%r8), %r11       # dst cursor
    add     %r9, %r11
    mov     %rbp, %rcx              # i countdown = m
.Li_loop:
    mov     %rbp, %rdx              # j countdown = m
.Lj_loop:
    mov     %rbp, %r15
    shr     $2, %r15                # number of full 4-wide k chunks
    test    %r15, %r15
    jz      .Lvec_done
.Lv_loop:
    vmovupd (%r10), %ymm0               # c
    vmovupd -8(%r10), %ymm1             # k-1
    vaddpd  8(%r10), %ymm1, %ymm1       # + k+1
    vaddpd  (%r10,%r13), %ymm1, %ymm1   # + j-1
    vaddpd  (%r10,%r8), %ymm1, %ymm1    # + j+1
    vaddpd  (%r10,%r14), %ymm1, %ymm1   # + i-1
    vaddpd  (%r10,%r9), %ymm1, %ymm1    # + i+1
    vmulpd  %ymm15, %ymm0, %ymm2        # 6*c
    vsubpd  %ymm2, %ymm1, %ymm1         # sum6 - 6*c
    vmulpd  %ymm14, %ymm1, %ymm1        # * 0.125
    vaddpd  %ymm0, %ymm1, %ymm1         # + c
    vmovupd %ymm1, (%r11)
    add     $32, %r10
    add     $32, %r11
    dec     %r15
    jnz     .Lv_loop
.Lvec_done:
    mov     %rbp, %rax
    and     $3, %rax                # leftover columns (0..3)
    jz      .Lrem_done
.Lrem_loop:
    vmovsd  (%r10), %xmm0
    vmovsd  -8(%r10), %xmm1
    vaddsd  8(%r10), %xmm1, %xmm1
    vaddsd  (%r10,%r13), %xmm1, %xmm1
    vaddsd  (%r10,%r8), %xmm1, %xmm1
    vaddsd  (%r10,%r14), %xmm1, %xmm1
    vaddsd  (%r10,%r9), %xmm1, %xmm1
    vmulsd  %xmm15, %xmm0, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11)
    add     $8, %r10
    add     $8, %r11
    dec     %rax
    jnz     .Lrem_loop
.Lrem_done:
    add     $16, %r10               # k wrap: (i,j,n-1) -> (i,j+1,1)
    add     $16, %r11
    dec     %rdx
    jnz     .Lj_loop
    lea     (%r10,%r8,2), %r10      # j wrap: (i,n-1,1) -> (i+1,1,1)
    lea     (%r11,%r8,2), %r11
    dec     %rcx
    jnz     .Li_loop

    xchg    %rbx, %r12              # swap src and dst
    dec     %rdi
    jnz     .Lsweep

.Lepilogue:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC_0p125:
    .double 0.125
.LC_6:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
