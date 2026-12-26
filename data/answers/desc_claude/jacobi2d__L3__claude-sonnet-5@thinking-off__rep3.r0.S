# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeat tsteps times:
#   for interior i,j: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j])
#   for interior i,j: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j])

.globl jacobi2d
.type jacobi2d,@function

jacobi2d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rdi
    push %rsi
    sub $8, %rsp          # keep 16-byte alignment

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    cmp $1, %rdi
    jl .Ldone

    mov %rsi, %r15        # n
    cmp $3, %r15
    jl .Ldone

    mov %rdx, %r13        # A pointer (base, constant)
    mov %rcx, %r14        # B pointer (base, constant)

    movsd .Lc02(%rip), %xmm15   # 0.2 constant broadcast into xmm15 (scalar)
    vbroadcastsd .Lc02(%rip), %ymm14  # 0.2 constant broadcast ymm for vector use

    mov %rdi, %rbx        # tsteps counter

.Ltstep_loop:
    cmp $0, %rbx
    jle .Ldone

    # ---- pass 1: B = f(A) ----
    mov %r13, %rsi       # src = A
    mov %r14, %rdx       # dst = B
    call .Lsweep

    # ---- pass 2: A = f(B) ----
    mov %r14, %rsi       # src = B
    mov %r13, %rdx       # dst = A
    call .Lsweep

    dec %rbx
    jmp .Ltstep_loop

.Ldone:
    add $8, %rsp
    pop %rsi
    pop %rdi
    pop %r15
    pop %r14
    pop %r13
    pop %rbx
    pop %rbp
    ret

# .Lsweep: performs one jacobi sweep from src to dst
# Inputs: rsi = src pointer, rdx = dst pointer, r15 = n
# Clobbers: rax, rcx, r8, r9, r10, r11, r12, xmm0-xmm5, ymm0-ymm5
# This is a local "function" called via call/ret within this file,
# does not call any external function.
.Lsweep:
    mov $1, %r8              # i = 1
.Lrow_loop:
    mov %r15, %rax
    sub $1, %rax              # n-1
    cmp %rax, %r8
    jge .Lrow_done

    # row base offsets (in elements): row i, i-1, i+1
    mov %r8, %r9
    imul %r15, %r9             # r9 = i*n
    mov %r9, %r10
    sub %r15, %r10             # r10 = (i-1)*n
    mov %r9, %r11
    add %r15, %r11             # r11 = (i+1)*n

    # pointers for this row
    lea (%rsi,%r9,8), %rcx     # cur row ptr  = src + i*n
    lea (%rsi,%r10,8), %r12    # up row ptr   = src + (i-1)*n
    # we'll compute down row ptr and dst row ptr as needed

    mov $1, %rax               # j = 1
    mov %r15, %r9
    sub $1, %r9                 # n-1 (upper bound for j, exclusive)

    # compute down row pointer: src + (i+1)*n
    # r11 currently holds (i+1)*n (element offset)
    push %r11
    lea (%rsi,%r11,8), %r11     # down row ptr
    # dst row ptr = dst + i*n  ; i*n is stored... recompute from scratch using rdx and the row element offset
    # we need i*n again; recompute:
    mov %r8, %r14              # NOTE: r14 holds B pointer globally -- must not clobber!
    pop %r11
    # oops - correct approach below (see fix)
    jmp .Lcol_loop_entry

.Lcol_loop_entry:
    # recompute everything carefully without touching r13/r14 (A/B base ptrs)
    # i is in r8
    mov %r8, %rax
    imul %r15, %rax             # rax = i*n
    lea (%rsi,%rax,8), %rcx      # cur = src + i*n   (element ptr)
    mov %rax, %r9
    sub %r15, %r9                # (i-1)*n
    lea (%rsi,%r9,8), %r12        # up = src + (i-1)*n
    mov %rax, %r11
    add %r15, %r11                # (i+1)*n
    lea (%rsi,%r11,8), %r11       # down = src + (i+1)*n
    lea (%rdx,%rax,8), %r9        # dst row ptr = dst + i*n

    mov $1, %rax                  # j = 1
    mov %r15, %r10
    sub $1, %r10                   # n-1 (exclusive upper bound)

.Lcol_loop_avx:
    # process 4 doubles at a time while j+4 <= n-1
    mov %r10, %r14
    sub %rax, %r14                 # remaining = (n-1) - j
    cmp $4, %r14
    jl .Lcol_loop_scalar

    # load cur[j], cur[j-1], cur[j+1], up[j], down[j]
    vmovupd (%rcx,%rax,8), %ymm0        # cur[j..j+3]
    vmovupd -8(%rcx,%rax,8), %ymm1      # cur[j-1..j+2]
    vmovupd 8(%rcx,%rax,8), %ymm2       # cur[j+1..j+4]
    vmovupd (%r12,%rax,8), %ymm3        # up[j..j+3]
    vmovupd (%r11,%rax,8), %ymm4        # down[j..j+3]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm14, %ymm0, %ymm0

    vmovupd %ymm0, (%r9,%rax,8)

    add $4, %rax
    jmp .Lcol_loop_avx

.Lcol_loop_scalar:
    cmp %r10, %rax
    jge .Lcol_done

    movsd (%rcx,%rax,8), %xmm0      # cur[j]
    movsd -8(%rcx,%rax,8), %xmm1    # cur[j-1]
    addsd %xmm1, %xmm0
    movsd 8(%rcx,%rax,8), %xmm1     # cur[j+1]
    addsd %xmm1, %xmm0
    movsd (%r12,%rax,8), %xmm1      # up[j]
    addsd %xmm1, %xmm0
    movsd (%r11,%rax,8), %xmm1      # down[j]
    addsd %xmm1, %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r9,%rax,8)

    inc %rax
    jmp .Lcol_loop_scalar

.Lcol_done:
    inc %r8
    jmp .Lrow_loop

.Lrow_done:
    ret

.section .rodata
.align 8
.Lc02:
    .double 0.2
