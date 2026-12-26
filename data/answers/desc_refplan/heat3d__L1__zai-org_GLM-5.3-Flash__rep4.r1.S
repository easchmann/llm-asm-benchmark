# heat3d - x86-64 GNU assembler (AT&T syntax), System V ABI
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Per half-step, for all interior (i,j,k):
#   dst[i][j][k] = src[i][j][k]
#                + 0.125*(src[i+1][j][k] - 2*src[i][j][k] + src[i-1][j][k])
#                + 0.125*(src[i][j+1][k] - 2*src[i][j][k] + src[i][j-1][k])
#                + 0.125*(src[i][j][k+1] - 2*src[i][j][k] + src[i][j][k-1])
# Source and destination (A/B) are swapped after every half-step, so tsteps
# iterations perform the A->B and B->A updates alternately. Boundaries fixed.

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    add %rdi,%rdi              # rdi = 2*tsteps half-steps

    mov %rsi,%r15
    imul %rsi,%r15
    shl $3,%r15                # r15 = 8*n*n (bytes per i-plane)
    shl $3,%rsi                # rsi = 8*n   (bytes per j-line)

    mov %rsi,%rax
    shr $3,%rax                # n
    sub $2,%rax                # n-2
    push %rax                  # [rsp+16] = n-2
    mov %rax,%rbx
    and $-4,%rbx
    add $1,%rbx                # vector-part k limit: 1 + ((n-2) & ~3)
    push %rbx                  # [rsp+8]
    and $3,%rax                # scalar-part iteration count
    push %rax                  # [rsp+0]

    lea .Lconst125(%rip),%rax
    vbroadcastsd (%rax),%ymm15 # ymm15 = 0.125 broadcast

.Lhalf:
    mov 16(%rsp),%r8           # i = n-2, counting down to 1
.Li:
    mov 16(%rsp),%r9           # j = n-2, counting down to 1
.Lj:
    # Line pointers for (i, j): rax = source line (i,j,0), r14 = dest line,
    # rbx = line (i-1), rbp = line (i+1), r12 = line (j-1), r13 = line (j+1).
    mov %r8,%r10
    imul %r15,%r10             # 8*n*n*i
    mov %r9,%r11
    imul %rsi,%r11             # 8*n*j
    add %r11,%r10
    lea (%r10,%rdx),%rax       # source line at offset (i*n + j)*n doubles
    lea (%r10,%rcx),%r14       # destination line at the same offset
    mov %rax,%rbx
    sub %r15,%rbx
    mov %rax,%rbp
    add %r15,%rbp
    mov %rax,%r12
    sub %rsi,%r12
    mov %rax,%r13
    add %rsi,%r13

    mov $1,%r10                # k = 1
    mov 8(%rsp),%r11           # vector end
    cmp %r11,%r10
    jae .Lnov                  # FIX: skip vector part when range is empty
.Lvec:
    vmovupd (%rax,%r10,8),%ymm3        # c = src[k..k+3]
    vaddpd %ymm3,%ymm3,%ymm4           # 2c
    vmovupd (%rbx,%r10,8),%ymm0        # src[i-1]
    vmovupd (%rbp,%r10,8),%ymm1        # src[i+1]
    vsubpd %ymm4,%ymm1,%ymm1           # src[i+1] - 2c
    vaddpd %ymm0,%ymm1,%ymm1           # + src[i-1]
    vmulpd %ymm15,%ymm1,%ymm1          # * 0.125
    vaddpd %ymm3,%ymm1,%ymm5           # c + 0.125*(...)
    vmovupd (%r12,%r10,8),%ymm0        # src[j-1]
    vmovupd (%r13,%r10,8),%ymm1        # src[j+1]
    vsubpd %ymm4,%ymm1,%ymm1
    vaddpd %ymm0,%ymm1,%ymm1
    vmulpd %ymm15,%ymm1,%ymm1
    vaddpd %ymm1,%ymm5,%ymm5
    vmovupd -8(%rax,%r10,8),%ymm0      # src[k-1 + lane]
    vmovupd 8(%rax,%r10,8),%ymm1       # src[k+1 + lane]
    vsubpd %ymm4,%ymm1,%ymm1
    vaddpd %ymm0,%ymm1,%ymm1
    vmulpd %ymm15,%ymm1,%ymm1
    vaddpd %ymm1,%ymm5,%ymm5
    vmovupd %ymm5,(%r14,%r10,8)        # dst[k..k+3]
    add $4,%r10
    cmp %r11,%r10
    jb .Lvec
.Lnov:                                 # r10 == vector limit here in all cases
    mov (%rsp),%r11
    test %r11,%r11
    jz .Lafters
.Lscl:
    vmovsd (%rax,%r10,8),%xmm3         # c = src[k]
    vaddsd %xmm3,%xmm3,%xmm4           # 2c
    vmovsd (%rbx,%r10,8),%xmm0         # src[i-1]
    vmovsd (%rbp,%r10,8),%xmm1         # src[i+1]
    vsubsd %xmm4,%xmm1,%xmm1
    vaddsd %xmm0,%xmm1,%xmm1
    vmulsd %xmm15,%xmm1,%xmm1
    vaddsd %xmm3,%xmm1,%xmm5
    vmovsd (%r12,%r10,8),%xmm0         # src[j-1]
    vmovsd (%r13,%r10,8),%xmm1         # src[j+1]
    vsubsd %xmm4,%xmm1,%xmm1
    vaddsd %xmm0,%xmm1,%xmm1
    vmulsd %xmm15,%xmm1,%xmm1
    vaddsd %xmm1,%xmm5,%xmm5
    vmovsd -8(%rax,%r10,8),%xmm0       # src[k-1]
    vmovsd 8(%rax,%r10,8),%xmm1        # src[k+1]
    vsubsd %xmm4,%xmm1,%xmm1
    vaddsd %xmm0,%xmm1,%xmm1
    vmulsd %xmm15,%xmm1,%xmm1
    vaddsd %xmm1,%xmm5,%xmm5
    vmovsd %xmm5,(%r14,%r10,8)         # dst[k]
    inc %r10
    dec %r11
    jnz .Lscl
.Lafters:
    dec %r9
    jnz .Lj
    dec %r8
    jnz .Li

    xchg %rdx,%rcx                     # swap source and destination
    dec %rdi
    jnz .Lhalf

    add $24,%rsp                       # drop the three constant slots
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    vzeroupper
    ret

    .section .rodata
    .align 32
.Lconst125:
    .double 0.125
