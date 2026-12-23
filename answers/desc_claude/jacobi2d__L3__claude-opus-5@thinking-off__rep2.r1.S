        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        cmp     $3, %rsi
        jl      .Ldone
        test    %rdi, %rdi
        jle     .Ldone

        mov     %rdi, %r15              # r15 = tsteps counter
        mov     %rsi, %rbx              # rbx = n
        mov     %rdx, %r13              # r13 = A
        mov     %rcx, %r14              # r14 = B

        lea     (,%rbx,8), %r12         # r12 = row stride in bytes = n*8

        vbroadcastsd .Lconst02(%rip), %ymm15    # 0.2 in all lanes

        mov     %rbx, %rax
        sub     $2, %rax                # rax = n-2 interior columns
        mov     %rax, %rbp
        and     $-4, %rbp               # rbp = vector column count (multiple of 4)
        sub     %rbp, %rax
        mov     %rax, %r10              # r10 = tail column count (0..3)

        mov     %rbx, %r9
        dec     %r9                     # r9 = n-1, row loop bound

.Ltime_loop:
        mov     %r13, %rdi              # src = A
        mov     %r14, %rsi              # dst = B
        call    .Lhalf_step

        mov     %r14, %rdi              # src = B
        mov     %r13, %rsi              # dst = A
        call    .Lhalf_step

        dec     %r15
        jnz     .Ltime_loop

        vzeroupper
.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

# ---------------------------------------------------------------------------
# Local subroutine: one half step dst[i][j] = 0.2*(src stencil)
#   in:  rdi = src base, rsi = dst base
#   uses (read-only): rbx = n, r12 = n*8, rbp = vec cols, r10 = tail cols,
#                     r9 = n-1, ymm15 = 0.2
#   clobbers: rax, rcx, rdx, rsi, rdi, r8, r11, ymm0/ymm1
# ---------------------------------------------------------------------------
.Lhalf_step:
        lea     (%rdi,%r12), %r8        # r8  = &src[1][0]
        lea     (%rsi,%r12), %r11       # r11 = &dst[1][0]
        mov     $1, %rdi                # i = 1

.Lrow_loop:
        cmp     %r9, %rdi
        jge     .Lhalf_done

        mov     %rbp, %rax              # remaining vector columns
        xor     %rcx, %rcx              # interior column index
        test    %rax, %rax
        jz      .Lscalar_tail

.Lvec_loop:
        lea     8(,%rcx,8), %rdx        # byte offset of column 1+rcx
        lea     (%r8,%rdx), %rsi        # rsi = &src[i][1+rcx]

        vmovupd (%rsi), %ymm0                   # center
        vaddpd  -8(%rsi), %ymm0, %ymm0          # + left
        vaddpd  8(%rsi), %ymm0, %ymm0           # + right
        vaddpd  (%rsi,%r12), %ymm0, %ymm0       # + down  (row i+1)
        neg     %r12
        vaddpd  (%rsi,%r12), %ymm0, %ymm0       # + up    (row i-1)
        neg     %r12
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rdx)

        add     $4, %rcx
        sub     $4, %rax
        jnz     .Lvec_loop

.Lscalar_tail:
        mov     %r10, %rax
        test    %rax, %rax
        jz      .Lrow_next

.Ltail_loop:
        lea     8(,%rcx,8), %rdx
        lea     (%r8,%rdx), %rsi

        vmovsd  (%rsi), %xmm0
        vaddsd  -8(%rsi), %xmm0, %xmm0
        vaddsd  8(%rsi), %xmm0, %xmm0
        vaddsd  (%rsi,%r12), %xmm0, %xmm0
        neg     %r12
        vaddsd  (%rsi,%r12), %xmm0, %xmm0
        neg     %r12
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rdx)

        inc     %rcx
        dec     %rax
        jnz     .Ltail_loop

.Lrow_next:
        add     %r12, %r8
        add     %r12, %r11
        inc     %rdi
        jmp     .Lrow_loop

.Lhalf_done:
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.Lconst02:
        .quad   0x3fc999999999999a      # 0.2
