/* spark_flattening(long n, const double *q, double *flat)

   flat[i] = min over j in i-1, i, i+1 of:
     d    = |p[j+1] - p[j-1]|
     beta = d / max(|p[j+2] - p[j-2]|, 1e-99)
     z    = d / (gamma[j] * p[j])
     if u[j+1] < u[j-1]:
         v1 = clamp((0.85 - beta) / (0.85 - 0.75), 0, 1)
         v2 = min((0.75 - z) / (0.75 - 0.25), 1)
         val = max(v1, v2)
     else val = 1

   Vectorized 4 cells per iteration with AVX, scalar remainder loop. */

    .text
    .p2align 4
    .globl spark_flattening
    .type  spark_flattening, @function

/* vector macro for one j, 4 lanes of i at a time
   rax = q + 7*i0 (byte pointer), O = byte offset of p[j] for lane 0
   scratch: xmm0-3, accumulator: xmm4, constants: xmm8-14 */
.macro FLATJ O
    movupd  \O-56(%rax), %xmm0        /* p[j-1] */
    movupd  \O+56(%rax), %xmm1        /* p[j+1] */
    movupd  \O-112(%rax), %xmm2       /* p[j-2] */
    movupd  \O+112(%rax), %xmm3       /* p[j+2] */
    vsubpd  %xmm0, %xmm1, %xmm1       /* p[j+1]-p[j-1] */
    vsubpd  %xmm2, %xmm3, %xmm3       /* p[j+2]-p[j-2] */
    vandpd  %xmm14, %xmm1, %xmm1      /* d */
    vandpd  %xmm14, %xmm3, %xmm3      /* |p[j+2]-p[j-2]| */
    vmaxpd  %xmm8, %xmm3, %xmm3       /* den >= 1e-99 */
    vdivpd  %xmm3, %xmm1, %xmm0       /* beta */
    movupd  \O+8(%rax), %xmm2         /* gamma[j] */
    movupd  \O(%rax), %xmm3           /* p[j] */
    vmulpd  %xmm3, %xmm2, %xmm2       /* gamma*p */
    vdivpd  %xmm2, %xmm1, %xmm1       /* z */
    vsubpd  %xmm0, %xmm9, %xmm2       /* 0.85-beta */
    vdivpd  %xmm12, %xmm2, %xmm2      /* /(0.85-0.75) */
    vminpd  %xmm10, %xmm2, %xmm2      /* clamp hi = 1 */
    vmaxpd  %xmm13, %xmm2, %xmm2      /* clamp lo = 0    -> v1 */
    vsubpd  %xmm1, %xmm11, %xmm3      /* 0.75-z */
    vaddpd  %xmm3, %xmm3, %xmm3       /* /(0.75-0.25)  (exact *2) */
    vminpd  %xmm10, %xmm3, %xmm3      /* cap at 1        -> v2 */
    vmaxpd  %xmm3, %xmm2, %xmm2       /* max(v1, v2) */
    movupd  \O+32(%rax), %xmm0        /* u[j+1] */
    movupd  \O-80(%rax), %xmm1        /* u[j-1] */
    vcmppd  $0x11, %xmm1, %xmm0, %xmm0  /* mask = u[j+1] < u[j-1] */
    vblendvpd %xmm0, %xmm2, %xmm10, %xmm0  /* val = mask ? val : 1.0 */
    vminpd  %xmm0, %xmm4, %xmm4       /* accumulate min over j */
.endm

/* scalar macro for one j (tail cells) */
.macro SLATJ O
    movsd   \O-56(%rax), %xmm0
    movsd   \O+56(%rax), %xmm1
    movsd   \O-112(%rax), %xmm2
    movsd   \O+112(%rax), %xmm3
    vsubsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm2, %xmm3, %xmm3
    vandpd  %xmm14, %xmm1, %xmm1
    vandpd  %xmm14, %xmm3, %xmm3
    vmaxsd  %xmm8, %xmm3, %xmm3
    vdivsd  %xmm3, %xmm1, %xmm0
    movsd   \O+8(%rax), %xmm2
    movsd   \O(%rax), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vdivsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm0, %xmm9, %xmm2
    vdivsd  %xmm12, %xmm2, %xmm2
    vminsd  %xmm10, %xmm2, %xmm2
    vmaxsd  %xmm13, %xmm2, %xmm2
    vsubsd  %xmm1, %xmm11, %xmm3
    vaddsd  %xmm3, %xmm3, %xmm3
    vminsd  %xmm10, %xmm3, %xmm3
    vmaxsd  %xmm3, %xmm2, %xmm2
    movsd   \O+32(%rax), %xmm0
    movsd   \O-80(%rax), %xmm1
    vcmpsd  $0x11, %xmm1, %xmm0, %xmm0
    vblendvpd %xmm0, %xmm2, %xmm10, %xmm0
    vminsd  %xmm0, %xmm4, %xmm4
.endm

spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    mov     %rsi, %rax             /* rax = q + 7*i0 */

    /* constants */
    vxorpd  %xmm13, %xmm13, %xmm13     /* 0.0 */
    vmovupd .Labsmask(%rip), %xmm14    /* abs mask */
    vbroadcastsd .Lcem99(%rip), %xmm8  /* 1e-99 */
    vbroadcastsd .Lcone(%rip), %xmm10  /* 1.0 */
    vbroadcastsd .Lc085(%rip), %xmm9   /* 0.85 */
    vbroadcastsd .Lc075(%rip), %xmm11  /* 0.75 */
    vsubpd  %xmm11, %xmm9, %xmm12      /* 0.85 - 0.75 */

    mov     %rdi, %r8
    shr     $2, %r8                    /* groups of 4 cells */
    test    %r8, %r8
    je      .Ltail

.Lhead:
    vmovapd %xmm10, %xmm4              /* acc = 1.0 in all lanes */
    FLATJ   144                        /* j = i-1 */
    FLATJ   200                        /* j = i */
    FLATJ   256                        /* j = i+1 */
    vmovupd %xmm4, (%rdx)
    add     $224, %rax                 /* advance 4 cells of q */
    add     $32, %rdx                  /* advance 4 flat entries */
    dec     %r8
    jne     .Lhead

.Ltail:
    mov     %rdi, %rcx
    and     $3, %rcx                   /* remaining cells */
    je      .Ldone
.Ltail_loop:
    movsd   %xmm10, %xmm4              /* acc = 1.0 */
    SLATJ   144
    SLATJ   200
    SLATJ   256
    movsd   %xmm4, (%rdx)
    add     $56, %rax                  /* advance 1 cell of q */
    add     $8, %rdx
    dec     %rcx
    jne     .Ltail_loop

.Ldone:
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.Lcem99:
    .double 1e-99
.Lc085:
    .double 0.85
.Lcone:
    .double 1.0
.Lc075:
    .double 0.75
