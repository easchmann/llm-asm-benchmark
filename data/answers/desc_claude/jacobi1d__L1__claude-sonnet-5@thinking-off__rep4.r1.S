/* call-id: 521288 */
.text
.globl jacobi1d
.type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15          # tsteps
    mov     %rsi, %r14          # n
    mov     %rdx, %r12          # A
    mov     %rcx, %r13          # B

    # m = n - 2  (number of elements to update, indices 1..n-2)
    mov     %r14, %rbx
    sub     $2, %rbx
    cmp     $0, %rbx
    jle     .Ldone               # nothing to do if n-2 <= 0

    test    %r15, %r15
    jle     .Ldone

    vbroadcastsd .Lthird(%rip), %ymm4

.Ltstep_loop:
    # ---- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3  for i=1..n-2 ----
    mov     %rbx, %r8           # r8 = count = n-2
    xor     %rsi, %rsi          # rsi = offset from 1, i.e. element index within [0, count)

    mov     %r8, %rax
    and     $-4, %rax           # rax = count rounded down to multiple of 4

.Lphase1_vec:
    cmp     %rax, %rsi
    jge     .Lphase1_tail
    lea     1(%rsi), %rcx       # i = rsi+1 (1-based index)
    vmovupd -8(%r12,%rcx,8), %ymm0   # A[i-1 .. i+2]
    vmovupd (%r12,%rcx,8), %ymm1     # A[i .. i+3]
    vmovupd 8(%r12,%rcx,8), %ymm2    # A[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rcx,8)
    add     $4, %rsi
    jmp     .Lphase1_vec

.Lphase1_tail:
    cmp     %r8, %rsi
    jge     .Lphase1_done
    lea     1(%rsi), %rcx
    movsd   -8(%r12,%rcx,8), %xmm0
    addsd   (%r12,%rcx,8), %xmm0
    addsd   8(%r12,%rcx,8), %xmm0
    mulsd   .Lthird(%rip), %xmm0
    movsd   %xmm0, (%r13,%rcx,8)
    inc     %rsi
    jmp     .Lphase1_tail

.Lphase1_done:

    # ---- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3  for i=1..n-2 ----
    xor     %rsi, %rsi
    mov     %r8, %rax
    and     $-4, %rax

.Lphase2_vec:
    cmp     %rax, %rsi
    jge     .Lphase2_tail
    lea     1(%rsi), %rcx
    vmovupd -8(%r13,%rcx,8), %ymm0
    vmovupd (%r13,%rcx,8), %ymm1
    vmovupd 8(%r13,%rcx,8), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r12,%rcx,8)
    add     $4, %rsi
    jmp     .Lphase2_vec

.Lphase2_tail:
    cmp     %r8, %rsi
    jge     .Lphase2_done
    lea     1(%rsi), %rcx
    movsd   -8(%r13,%rcx,8), %xmm0
    addsd   (%r13,%rcx,8), %xmm0
    addsd   8(%r13,%rcx,8), %xmm0
    mulsd   .Lthird(%rip), %xmm0
    movsd   %xmm0, (%r12,%rcx,8)
    inc     %rsi
    jmp     .Lphase2_tail

.Lphase2_done:

    dec     %r15
    jnz     .Ltstep_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size jacobi1d, .-jacobi1d

.section .rodata
.align 8
.Lthird:
    .quad 0x3FD5555555555555   # 1.0/3.0
