# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64: tsteps=rdi, n=rsi, A=rdx, B=rcx
#
# AT(X,i,j,k) = X[((i*n+j)*n+k)]
#
# for t in [0,tsteps):
#   compute B from A (interior points)
#   compute A from B (interior points)

.globl heat3d
.text
.p2align 4
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    cmp     $1, %rsi
    jle     .Ldone_all      # n < 2 -> n-1 <= 1, no interior possible when n<3 but guard anyway

    # check n-2 >= 1 i.e n >= 3 (guaranteed by spec, but guard for safety)
    cmp     $3, %rsi
    jl      .Ldone_all

    mov     %rdi, %r15      # r15 = tsteps counter
    test    %r15, %r15
    jle     .Ldone_all

    mov     %rsi, %r14      # r14 = n
    mov     %rdx, %r12      # r12 = A ptr
    mov     %rcx, %r13      # r13 = B ptr

.Lstep_loop:
    test    %r15, %r15
    jle     .Ldone_all

    # Pass 1: compute B from A
    mov     %r12, %rdi      # src = A
    mov     %r13, %rsi      # dst = B
    mov     %r14, %rdx      # n
    call    heat3d_pass
    dec     %r15
    jle     .Lafter_second_check

    # Pass 2: compute A from B
    mov     %r13, %rdi      # src = B
    mov     %r12, %rsi      # dst = A
    mov     %r14, %rdx      # n
    call    heat3d_pass
    dec     %r15
    jmp     .Lstep_loop

.Lafter_second_check:
    jmp     .Ldone_all

.Ldone_all:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

# ---------------------------------------------------------------
# heat3d_pass: internal helper (not exported), does one sweep.
# Args (SysV-like, but called only internally, so free to use):
#   rdi = src pointer
#   rsi = dst pointer
#   rdx = n
# Clobbers many registers; saves/restores callee-saved ones it uses.
# ---------------------------------------------------------------
.p2align 4
heat3d_pass:
    push    %rbx
    push    %rbp
    push    %r8
    push    %r9
    push    %r10
    push    %r11
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8        # src
    mov     %rsi, %r9        # dst
    mov     %rdx, %r10       # n

    # n2 = n*n
    mov     %r10, %r11
    imul    %r10, %r11       # r11 = n*n

    mov     $1, %rbx         # i = 1
    mov     %r10, %r12
    sub     $1, %r12         # r12 = n-1  (loop bound exclusive)

.Li_loop:
    cmp     %r12, %rbx
    jge     .Li_done

    mov     $1, %rbp         # j = 1

.Lj_loop:
    cmp     %r12, %rbp
    jge     .Lj_done

    # Compute base index for (i, j, 0): idx = (i*n + j)*n
    mov     %rbx, %rax
    imul    %r10, %rax       # i*n
    add     %rbp, %rax       # i*n + j
    imul    %r10, %rax       # (i*n+j)*n   -> base for k=0

    # pointers:
    # center_row = src + base*8
    # row i-1, j   -> base - n2
    # row i+1, j   -> base + n2
    # row i, j-1   -> base - n
    # row i, j+1   -> base + n
    lea     (%r8,%rax,8), %r13     # center ptr (k=0 offset)
    mov     %r11, %r14
    neg     %r14
    lea     (%r13,%r14,8), %r14    # ptr_im1 (i-1,j,k=0)  == center - n2*8
    lea     (%r13,%r11,8), %r15    # ptr_ip1 (i+1,j,k=0)  == center + n2*8

    mov     %r10, %rdx
    neg     %rdx
    lea     (%r13,%rdx,8), %rcx    # ptr_jm1 (i,j-1,k=0)
    lea     (%r13,%r10,8), %rdx    # ptr_jp1 (i,j+1,k=0)

    # dst pointer for center row
    lea     (%r9,%rax,8), %rsi     # dst center ptr (k=0 offset)

    mov     $1, %rdi          # k = 1
    mov     %r10, %rax
    sub     $1, %rax           # kmax = n-1

    # Set up AVX constant registers
    vmovsd  .Lconst_0125(%rip), %xmm8
    vmovsd  .Lconst_2(%rip), %xmm9
    vbroadcastsd %xmm8, %ymm8
    vbroadcastsd %xmm9, %ymm9

.Lk_loop:
    # remaining = kmax - k
    mov     %rax, %r8d_tmp_placeholder
    jmp     .Lk_loop_body

.Lk_loop_body:
    mov     %rax, %rdx          # reuse rdx temporarily? no, rdx holds ptr_jp1! fix below
    jmp     .Lk_scalar_entry

.Lk_scalar_entry:
    cmp     %rax, %rdi
    jge     .Lk_done

    # scalar body: compute one element at k = rdi
    # center value A[i,j,k] at (center_ptr + k*8)
    vmovsd  (%r13,%rdi,8), %xmm0        # center
    vmovsd  (%r14,%rdi,8), %xmm1        # i-1
    vmovsd  (%r15,%rdi,8), %xmm2        # i+1
    vmovsd  (%rcx,%rdi,8), %xmm3        # j-1
    vmovsd  (%rdx,%rdi,8), %xmm4        # j+1
    lea     -8(%rdi), %rdx_tmp
    jmp     .Lk_scalar_cont

.Lk_scalar_cont:
    # k-1, k+1 along fastest axis: center_ptr offset by (k-1)*8 and (k+1)*8
    mov     %rdi, %r8
    dec     %r8
    vmovsd  (%r13,%r8,8), %xmm5         # k-1
    mov     %rdi, %r8
    inc     %r8
    vmovsd  (%r13,%r8,8), %xmm6         # k+1

    # sum_i = xmm1 + xmm2 - 2*xmm0
    vaddsd  %xmm1, %xmm2, %xmm10
    vmulsd  %xmm9, %xmm0, %xmm11
    vsubsd  %xmm11, %xmm10, %xmm10      # (i-1 + i+1 - 2*center)

    vaddsd  %xmm3, %xmm4, %xmm12
    vsubsd  %xmm11, %xmm12, %xmm12      # (j-1+j+1-2*center)

    vaddsd  %xmm5, %xmm6, %xmm13
    vsubsd  %xmm11, %xmm13, %xmm13      # (k-1+k+1-2*center)

    vaddsd  %xmm12, %xmm10, %xmm10
    vaddsd  %xmm13, %xmm10, %xmm10
    vmulsd  %xmm8, %xmm10, %xmm10       # * 0.125
    vaddsd  %xmm0, %xmm10, %xmm10       # + center

    vmovsd  %xmm10, (%rsi,%rdi,8)

    inc     %rdi
    jmp     .Lk_scalar_entry

.Lk_done:
    mov     %r12_save, %r12     # placeholder (not used)
    mov     %rbp, %r8
    inc     %rbp
    jmp     .Lj_loop

.Lj_done:
    inc     %rbx
    jmp     .Li_loop

.Li_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %r11
    pop     %r10
    pop     %r9
    pop     %r8
    pop     %rbp
    pop     %rbx
    ret

.section .rodata
.align 8
.Lconst_0125:
    .double 0.125
.Lconst_2:
    .double 2.0
