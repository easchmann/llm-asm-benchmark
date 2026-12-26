        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # Nothing to do if there are no interior points.
        cmp     $3, %rsi
        jl      .Ldone
        test    %rdi, %rdi
        jle     .Ldone

        mov     %rdi, %r15              # r15 = tsteps counter
        mov     %rsi, %rbx              # rbx = n
        mov     %rdx, %r13              # r13 = A
        mov     %rcx, %r14              # r14 = B

        lea     (,%rbx,8), %r12         # r12 = row stride in bytes = n*8

        # Broadcast 0.2 into ymm15 (and xmm15 for scalar use).
        vmovsd  .Lconst02(%rip), %xmm15
        vbroadcastsd .Lconst02(%rip), %ymm15

        # Number of interior columns = n-2; vector trip count and tail.
        mov     %rbx, %rax
        sub     $2, %rax                # rax = n-2 interior columns
        mov     %rax, %r8
        and     $-4, %r8                # r8 = vectorized column count (multiple of 4)
        mov     %rax, %r9
        sub     %r8, %r9                # r9 = tail column count (0..3)
        mov     %r8, -8(%rbp)           # spill: vector count
        mov     %r9, -16(%rbp)          # spill: tail count

.Ltime_loop:
        # ---- half step 1: A -> B ----
        mov     %r13, %rdi              # src = A
        mov     %r14, %rsi              # dst = B
        call    .Lhalf_step

        # ---- half step 2: B -> A ----
        mov     %r14, %rdi              # src = B
        mov     %r13, %rsi              # dst = A
        call    .Lhalf_step

        dec     %r15
        jnz     .Ltime_loop

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

# ---------------------------------------------------------------------------
# Internal (non-ABI) helper, reached with `call` so it is not an external call.
#   rdi = src base, rsi = dst base
#   rbx = n, r12 = n*8, ymm15/xmm15 = 0.2
#   -8(%rbp)  = vector column count (multiple of 4)
#   -16(%rbp) = tail column count
# Clobbers: rax, rcx, rdx, r8, r9, r10, r11, rdi, rsi, xmm0-xmm5
# ---------------------------------------------------------------------------
.Lhalf_step:
        mov     %rbx, %r11
        sub     $1, %r11                # r11 = last row index + 0 -> loop i in [1, n-2]
        # row pointers for i = 1
        lea     (%rdi,%r12), %r8        # r8  = &src[1][0]
        lea     (%rsi,%r12), %r9        # r9  = &dst[1][0]
        mov     $1, %r10                # r10 = i

.Lrow_loop:
        cmp     %r11, %r10
        jge     .Lhalf_done             # stop when i == n-1

        mov     -8(%rbp), %rax          # rax = vector count
        xor     %rcx, %rcx              # rcx = column offset counter (0-based over interior)

        test    %rax, %rax
        jz      .Lscalar_tail

.Lvec_loop:
        # byte offset of src[i][1 + rcx] is 8 + rcx*8
        lea     8(,%rcx,8), %rdx

        vmovupd (%r8,%rdx), %ymm0               # center
        vaddpd  -8(%r8,%rdx), %ymm0, %ymm0      # + left
        vaddpd  8(%r8,%rdx), %ymm0, %ymm0       # + right
        mov     %r8, %rdi
        sub     %r12, %rdi
        vaddpd  (%rdi,%rdx), %ymm0, %ymm0       # + up
        lea     (%r8,%r12), %rdi
        vaddpd  (%rdi,%rdx), %ymm0, %ymm0       # + down
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r9,%rdx)

        add     $4, %rcx
        sub     $4, %rax
        jnz     .Lvec_loop

.Lscalar_tail:
        mov     -16(%rbp), %rax         # tail count
        test    %rax, %rax
        jz      .Lrow_next

.Ltail_loop:
        lea     8(,%rcx,8), %rdx

        vmovsd  (%r8,%rdx), %xmm0
        vaddsd  -8(%r8,%rdx), %xmm0, %xmm0
        vaddsd  8(%r8,%rdx), %xmm0, %xmm0
        mov     %r8, %rdi
        sub     %r12, %rdi
        vaddsd  (%rdi,%rdx), %xmm0, %xmm0
        lea     (%r8,%r12), %rdi
        vaddsd  (%rdi,%rdx), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rdx)

        inc     %rcx
        dec     %rax
        jnz     .Ltail_loop

.Lrow_next:
        add     %r12, %r8
        add     %r12, %r9
        inc     %r10
        jmp     .Lrow_loop

.Lhalf_done:
        vzeroupper
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.Lconst02:
        .quad   0x3fc999999999999a      # 0.2
